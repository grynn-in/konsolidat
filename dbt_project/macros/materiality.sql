{# ============================================================
   The materiality floor (konsolidat#209): the amount below which a posting,
   a reconciliation difference or a tie-out gap is treated as zero.

   Policy, decided by Deepak Pai, 18 Sep 2026: the floor is declared on the
   Consolidation Group ROOT (`materiality_floor`, a Float); when it is blank
   (0) the floor is half the smallest unit of the group's reporting currency,
   read from ISO Currency.minor_unit (konsol writes epm_gold.currencies):
   minor unit 2 -> 0.005, 0 -> 0.5, 3 -> 0.0005. A flat 0.005 for everyone
   was rejected: it is a hundred times too fine for a zero-decimal currency
   and ten times too coarse for a three-decimal one.

   Mechanism, decided by Deepak Pai, 27 Nov 2026: option B. The floor is
   resolved PER GROUP IN SQL from epm_gold.consolidation_groups and
   epm_gold.currencies, never passed as a dbt var, so a shell `dbt build`, an
   Assertion Run and an orchestrator build all read the same floor with
   nothing to pass. gold_materiality_floor is the inspection record (declared,
   default, effective, source per group). Rejected: A, one floor per build
   (wrong for a site with a USD group and a JPY group); C, a per-group map
   passed with --vars (two resolvers).

   How to write a comparison:
     * an amount in a group's REPORTING currency (group_amount, a journal
       line, a translated side):   abs(x) > {{ materiality_floor('consolidation_group') }}
       inside a Jinja expression:  'abs(x) > ' ~ materiality_floor('consolidation_group')
     * an amount in another currency (an entity's local amount, a deal
       header in its own currency): {{ currency_materiality_floor('currency_a') }}
       which is half that currency's minor unit; a group's declared floor is
       a reporting-currency figure and does not apply to it.
   tests/test_materiality_literal.py keeps the literal 0.005 and the old
   argument-less call out of every model, macro and test.

   Why a scalar Map and not a join. ClickHouse 24.8 has no correlated
   subquery, so "this row's group's floor" is an uncorrelated scalar
   subquery that builds Map(group -> floor) once per query, indexed by the
   row's group. A call site therefore stays a one-line comparison instead of
   a join threaded through every CTE and HAVING.

   Why it throws. join_use_nulls=0 would read a missing group or minor unit
   as 0, and nobody could tell 0 from a declared JPY scale. A group that
   reaches a comparison without a resolvable floor (no root row, no
   reporting currency, or a currency with no currencies row) must FAIL
   loudly, never fall back to 0.005: throwIf ERRORS the query, naming this
   issue and gold_materiality_floor, whose rows name the group and the
   problem; assert_materiality_floor_resolved refuses the build with the
   same list. ClickHouse evaluates `and`, `or`, `if` and `multiIf` lazily
   for functions that can throw (short_circuit_function_evaluation), so a
   guarded branch (`has_root = 1 and abs(x) > floor`) does not throw for
   the rows the guard excludes.
   ============================================================ #}

{# THE ONE PATH from a group to its floor: the root row (data_area_id '')
   INNER JOINed to the currencies row of its reporting currency, one row per
   group that HAS a floor. declared_floor is the root's materiality_floor
   (0 = blank, Float columns do not distinguish them); default_floor is half
   a minor unit; effective_floor is the declared one when > 0, else the
   default; floor_source says which. A group not in this relation has no
   floor: gold_materiality_floor lists it with the reason. Aggregated with
   any() per column so a duplicated root row cannot double a group
   (assert_consolidation_group_root_unique names the duplicate). #}
{% macro group_materiality_floors() -%}
(select
     g.consolidation_group as consolidation_group,
     any(g.reporting_currency) as currency,
     toInt32(any(c.minor_unit)) as minor_unit,
     toFloat64(any(g.materiality_floor)) as declared_floor,
     0.5 * pow(10, -toInt32(any(c.minor_unit))) as default_floor,
     if(toFloat64(any(g.materiality_floor)) > 0,
        toFloat64(any(g.materiality_floor)),
        0.5 * pow(10, -toInt32(any(c.minor_unit)))) as effective_floor,
     if(toFloat64(any(g.materiality_floor)) > 0, 'declared', 'currency minor unit') as floor_source
 from {{ source('epm_gold', 'consolidation_groups') }} as g
 inner join {{ source('epm_gold', 'currencies') }} as c
     on c.currency_code = g.reporting_currency
 where g.data_area_id = ''
 group by g.consolidation_group)
{%- endmacro %}

{# Map(consolidation_group -> effective_floor), one scalar subquery per query. #}
{% macro _materiality_floor_map() -%}
(select mapFromArrays(groupArray(consolidation_group), groupArray(effective_floor)) from {{ group_materiality_floors() }})
{%- endmacro %}

{# The group's effective floor for the row whose group is `group_expr` (a
   column or expression in scope, e.g. 'consolidation_group' or
   'd.consolidation_group'). Throws when the group has no floor; see the
   header. TRANSITIONAL: with no argument it is still the old constant, so
   the call sites can move one commit at a time; the argument becomes
   required when the last one has moved (tests/test_materiality_literal.py). #}
{% macro materiality_floor(group_expr=none) -%}
{%- if group_expr is none -%}
0.005
{%- else -%}
if(throwIf(not mapContains({{ _materiality_floor_map() }}, {{ group_expr }}), 'konsolidat#209: a consolidation group in this query has no materiality floor (no root row, no reporting currency, or a reporting currency with no ISO minor unit on record); gold_materiality_floor names it'), 0.0, {{ _materiality_floor_map() }}[{{ group_expr }}])
{%- endif -%}
{%- endmacro %}

{# Map(currency_code -> half a minor unit). #}
{% macro _currency_floor_map() -%}
(select mapFromArrays(groupArray(currency_code), groupArray(half_unit))
 from (select currency_code, 0.5 * pow(10, -toInt32(any(minor_unit))) as half_unit
       from {{ source('epm_gold', 'currencies') }} group by currency_code))
{%- endmacro %}

{# Half a minor unit of the currency `currency_expr` names: the floor for an
   amount that is NOT in a group's reporting currency (an entity's local
   amount, a deal header stated in its own currency). The decided default
   rule applied to the amount's own currency; a group's declared floor is a
   reporting-currency figure and is not read here. Throws when the currency
   has no currencies row (konsol writes one per ISO Currency), so a blank
   or unknown currency is refused, never judged at 0. #}
{% macro currency_materiality_floor(currency_expr) -%}
if(throwIf(not mapContains({{ _currency_floor_map() }}, {{ currency_expr }}), 'konsolidat#209: a currency in this query has no ISO minor unit on record (epm_gold.currencies, written from konsol ISO Currency), so no materiality floor can be derived for it'), 0.0, {{ _currency_floor_map() }}[{{ currency_expr }}])
{%- endmacro %}

{# konsolidat#245. REMOVED: divisible_share().

   It existed to bound how far a slice could be moved when a side's slices
   offset, and it did not work. Guarding the NET against the GROSS still
   allowed 50.5x — a -1000 leg became -50,500 and +49,500 — and the comment
   here claimed 100x, which was wrong in the other direction. Both the
   threshold and its justification ("there is no honest way to attribute the
   leg") were over-claims: an honest attribution does exist, and layer 2 now
   uses it. Shares are abs(slice) / gross, which is bounded by construction, so
   there is no ratio to threshold. See gold_fully_consolidated_tb layer 2. #}

{# konsolidat#245, decision 1B (Deepak Pai, 9 Oct 2026), CONSTANT CORRECTED
   after review round 5.

   How much of a leg a side's own activity must cover before the leg is
   apportioned across that side's slices.

   IT IS 1.0, and that is arithmetic rather than taste. A slice receives
   |leg| x aligned_i / aligned_gross, so it receives no more than its own
   aligned movement exactly when aligned_gross >= |leg|. At the 0.5 I first
   wrote, the gate permitted |leg| <= 2 x aligned_gross — so a slice could take
   TWICE what it booked, and round 5 measured a cost centre that had ever
   booked +100 ending at -100 on an intercompany receivable, with the account
   total exactly right. That is the fourth time a guard on this layer BOUNDED
   magnification instead of removing it (100000x, then 50.5x, then 2x).

   1.0 is also what the next sentence always implied: a side cannot explain a
   leg its own activity does not account for. The 0.5 contradicted it, which is
   the same comment-versus-code mismatch round 3 found.

   Below the bound the whole leg goes on ONE blank slice — the same answer this
   layer gives for a side it knows nothing about, and a declared loss of detail
   rather than an invented split.

   assert_ic_slice_not_moved_past_its_own encodes the invariant directly, and
   is the only assertion in this layer that is not satisfied by construction. #}
{% macro leg_coverage() %}1.0{% endmacro %}

{# konsolidat#209 (Deepak Pai, 18 Sep 2026: materiality follows the currency's
   ISO minor unit; a flat default was rejected). THE ONE PATH from a group to
   its currency's minor unit: the group's reporting currency on its root row
   (data_area_id '') and the currencies row konsol writes from ISO
   Currency.minor_unit. A relation, one row per group that HAS a minor unit.

   An INNER JOIN on purpose. join_use_nulls=0 would fill a missing minor unit
   with 0 (the JPY scale) and nobody could tell it from a declared 0, so a
   caller that needs every group LEFT JOINs this relation and reads
   has_minor_unit, which is 0 only on a join miss. A group not in it is
   refused or reported by the caller's test, never judged at a default:
   assert_topside_journal_balanced ('no currency') and
   assert_ic_group_currency_has_minor_unit. group_materiality_floors() above
   is the same path with the floor derived; the two agree by construction
   (same root row, same currencies row). #}
{% macro group_minor_units() -%}
(select
     g.consolidation_group as consolidation_group,
     any(g.reporting_currency) as currency,
     toInt32(any(c.minor_unit)) as minor_unit,
     toUInt8(1) as has_minor_unit
 from {{ source('epm_gold', 'consolidation_groups') }} as g
 inner join {{ source('epm_gold', 'currencies') }} as c
     on c.currency_code = g.reporting_currency
 where g.data_area_id = ''
 group by g.consolidation_group)
{%- endmacro %}

{# konsolidat#395, decided 27 Nov 2026 by Deepak Pai: option B (rejected: A,
   a fixed 4 places with its limit stated; C, summing these layers in
   Decimal). The 1B coverage comparison, at the GROUP CURRENCY's ISO minor
   unit. THE ONE DEFINITION: gold_fully_consolidated_tb (the to-date split and
   both legs of the period split) and assert_ic_slice_to_date_eliminated all
   write {{ ic_leg_covered(aligned_gross, leg, minor_unit, has_minor_unit) }},
   so the test and the model cannot decide a side differently. minor_unit and
   has_minor_unit come from group_minor_units(), LEFT JOINed on the group.

   Why rounded. IC is eliminated in full, so aligned_gross equals |leg| in
   exact arithmetic at every point, and the comparison sits on its edge. Both
   sides are Float64 sums, and ClickHouse adds in parallel in no fixed order,
   so each lands a little above or below the true value (~5e-10 measured on an
   example). Unrounded, a sum that landed below gave "not covered" and moved
   the WHOLE leg to the blank slice, and a rebuild could decide the other way.
   Two periods of 0.1 and 0.2 make a leg of 0.30000000000000004 against a
   slice of 0.3.

   Why the minor unit, not a fixed scale. This follows the 18 Sep 2026
   decision that materiality follows the currency's minor unit (konsolidat#209).
   Float64 error grows with the size of the sum, so a fixed 4 places absorbs
   it only while it stays below 0.00005: a simulation of two summation orders
   over 200 two-place amounts gave rounded results that differ from sums of
   about 1e10, ordinary in JPY, KRW, IDR or VND. At the minor unit it gave 0
   differences up to 1e13. Rounding is round(x * 10^minor_unit) on both sides,
   not round(x, minor_unit), so the scale may be a column.

   What it accepts (the trade-off decided with B):
     * Both sides are rounded, so a side is split when its aligned gross is up
       to ONE minor unit short of the leg, and its slices then take up to one
       minor unit more, in total, than they moved. With amounts at the minor
       unit the true sums are whole units and the shortfall is 0; it can be
       non-zero only for amounts finer than the unit (translated amounts).
     * The remaining limit is Float64 noise against one minor unit: past about
       1e13 group-currency units, or on a true value that falls exactly on a
       half unit, the two rounded sums can still differ.
     * A group with no minor unit (no reporting currency, or one with no
       currencies row) is never split: has_minor_unit = 0 makes the side "not
       covered", so the whole leg goes on the blank slice, and
       assert_ic_group_currency_has_minor_unit refuses the build, naming the
       group and the currency. #}
{% macro ic_leg_covered(aligned_gross, leg, minor_unit, has_minor_unit) -%}
({{ has_minor_unit }} = 1 and round({{ aligned_gross }} * pow(10, {{ minor_unit }})) >= round({{ leg_coverage() }} * abs({{ leg }}) * pow(10, {{ minor_unit }})))
{%- endmacro %}
