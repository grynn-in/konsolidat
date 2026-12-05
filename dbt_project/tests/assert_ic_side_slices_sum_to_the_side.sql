-- konsolidat#245 option D / layer 2 option C (Deepak Pai, 6 Oct 2026).
--
-- gold_ic_side_slices must be gold_ic_reconciliation's `sides` CTE split by the
-- declared dimensions and NOTHING ELSE: same source, same filters, same join.
-- Every slice of a side must therefore sum to exactly that side's movement.
--
-- Round 4, F7: this identity is NOT what makes the split exact — layer 2
-- weights by magnitude, which is an allocation, and is bounded regardless.
-- What the identity buys is that the apportionment base is the same movement
-- gold_ic_reconciliation reconciles, so the two cannot drift apart. If it breaks — a different filter, a join that fans out, a
-- dimension column that is NULL rather than '' — the split silently
-- redistributes an elimination across slices whose amounts no longer add up to
-- what was eliminated, and every row still balances. This test is the guard
-- against that, so it is error severity, not warn.
--
-- One row per side whose slices do not reconcile, with both figures.
-- Compared with the group's materiality floor (the local measure with its entity's currency floor,
-- konsolidat#209 option B), not exact equality: both sides are
-- Float64 sums and a slice split changes the summation order.
with per_side as (
    select
        x.consolidation_group as consolidation_group,
        x.fiscal_year as fiscal_year,
        x.fiscal_period as fiscal_period,
        x.entity as entity,
        x.partner as partner,
        x.account as account,
        sum(x.mov_local) as sliced_local,
        sum(x.mov_translated) as sliced_translated,
        sum(x.mov_group) as sliced_group,
        {# the entity's currency, so a side missing from the reconciliation still names
           the currency its local measure is in (konsolidat#209 option B) #}
        any(ec.accounting_currency) as slice_currency
    from {{ ref('gold_ic_side_slices') }} as x
    left join (
        select data_area_id, any(accounting_currency) as accounting_currency
        from {{ ref('silver_entity_currencies') }}
        group by data_area_id
    ) as ec
        on ec.data_area_id = x.entity
    group by x.consolidation_group, x.fiscal_year, x.fiscal_period, x.entity, x.partner, x.account
),

reconciliation_side as (
    select
        ctb.consolidation_group as consolidation_group,
        ctb.fiscal_year as fiscal_year,
        ctb.fiscal_period as fiscal_period,
        ctb.data_area_id as entity,
        ctb.partner_data_area_id as partner,
        ctb.main_account as account,
        ifNull(toFloat64(sum(ctb.local_amount)), 0) as side_local,
        ifNull(toFloat64(sum(ctb.translated_amount)), 0) as side_translated,
        ifNull(toFloat64(sum(ctb.group_amount)), 0) as side_group,
        any(ctb.accounting_currency) as side_currency
    from {{ ref('gold_consolidated_trial_balance') }} as ctb
    inner join ({{ ic_account_map() }}) as ica
        on ctb.main_account = ica.account
    where ctb.partner_data_area_id != ''
      and ctb.partner_data_area_id != ctb.data_area_id
    group by
        ctb.consolidation_group,
        ctb.fiscal_year,
        ctb.fiscal_period,
        ctb.data_area_id,
        ctb.partner_data_area_id,
        ctb.main_account
),

{# PR #260 review F4: both sides, never an inner join. With an inner join a side MISSING ENTIRELY from
   gold_ic_side_slices produced no row and the test passed — and a filter that drops whole sides is exactly
   what sends layer 2 down its join-miss path. has_slices = 0 means "no slice rows at all".

   konsolidat#209 option B: a UNION ALL + GROUP BY, not a FULL OUTER JOIN. Under join_use_nulls=0 a join miss
   fills the missing side's columns with '' and 0, and ClickHouse 24.8 evaluates the floor lookup on every
   row whatever the guard says, so a miss handed it a blank key and the test errored. Here the group is a
   GROUP BY key (always real) and the currency is the entity's, from whichever side carried it.

   KNOWN LIMITATION (re-review finding 3): reconciliation_side above is a hand copy of gold_ic_side_slices'
   own query — same source, same ic_account_map() join, same two partner filters — so on today's code
   neither side can hold a key the other lacks, and no branch here can fire. It guards against the model
   DRIFTING from the reconciliation later, which is worth having, and it is not evidence about layer 2's
   output. #}
both_sides as (
    select consolidation_group, fiscal_year, fiscal_period, entity, partner, account,
           side_local, side_translated, side_group,
           toFloat64(0) as sliced_local, toFloat64(0) as sliced_translated, toFloat64(0) as sliced_group,
           toUInt8(1) as has_side, toUInt8(0) as has_slices, side_currency as currency
    from reconciliation_side
    union all
    select consolidation_group, fiscal_year, fiscal_period, entity, partner, account,
           toFloat64(0), toFloat64(0), toFloat64(0),
           sliced_local, sliced_translated, sliced_group,
           toUInt8(0), toUInt8(1), slice_currency
    from per_side
),

compared as (
    select
        consolidation_group, fiscal_year, fiscal_period, entity, partner, account,
        sum(side_local) as side_local, sum(side_translated) as side_translated, sum(side_group) as side_group,
        sum(sliced_local) as sliced_local, sum(sliced_translated) as sliced_translated, sum(sliced_group) as sliced_group,
        max(has_side) as has_side, max(has_slices) as has_slices,
        anyIf(currency, currency != '') as currency
    from both_sides
    group by consolidation_group, fiscal_year, fiscal_period, entity, partner, account
)

select
    consolidation_group,
    fiscal_year,
    fiscal_period,
    entity,
    partner,
    account,
    has_side,
    has_slices,
    side_group,
    sliced_group,
    side_group - sliced_group as difference
from compared
{# a side with slices but no reconciliation row is a drift whatever its size #}
where (has_side = 0 and (sliced_group != 0 or sliced_local != 0 or sliced_translated != 0))
   or abs(side_group - sliced_group) > {{ materiality_floor('consolidation_group') }}
   or abs(side_local - sliced_local) > {{ currency_materiality_floor('currency') }}
   or abs(side_translated - sliced_translated) > {{ materiality_floor('consolidation_group') }}
