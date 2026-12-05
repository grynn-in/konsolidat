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
)

select
    r.consolidation_group,
    r.fiscal_year,
    r.fiscal_period,
    r.entity,
    r.partner,
    r.account,
    r.side_group,
    s.sliced_group,
    r.side_group - s.sliced_group as difference
{# PR #260 review F4: a FULL join, not an inner one. With an inner join a side
   MISSING ENTIRELY from gold_ic_side_slices produced no row and the test
   passed — and a filter that drops whole sides is exactly what sends layer 2
   down its join-miss path. s.entity = '' now means "no slice rows at all",
   which under join_use_nulls=0 is how an unmatched side reads.

   KNOWN LIMITATION (re-review finding 3): reconciliation_side below is a hand
   copy of gold_ic_side_slices' own query — same source, same ic_account_map()
   join, same two partner filters — so on today's code neither side of this
   join can hold a key the other lacks, and no branch here can fire. It guards
   against the model DRIFTING from the reconciliation later, which is worth
   having, and it is not evidence about layer 2's output. #}
from reconciliation_side as r
full outer join per_side as s
    on r.consolidation_group = s.consolidation_group
    and r.fiscal_year = s.fiscal_year
    and r.fiscal_period = s.fiscal_period
    and r.entity = s.entity
    and r.partner = s.partner
    and r.account = s.account
{# a side missing from the reconciliation (r.entity = '') is a drift whatever its size. The floor keys are
   read from whichever side exists: under join_use_nulls=0 the missing side's group and currency read '', and
   ClickHouse evaluates the lookup for every row (lazy evaluation does not survive the FULL JOIN), so a key
   is never left blank. #}
where (r.entity = '' and (s.sliced_group != 0 or s.sliced_local != 0 or s.sliced_translated != 0))
   or abs(r.side_group - s.sliced_group) > {{ materiality_floor("if(r.entity != '', r.consolidation_group, s.consolidation_group)") }}
   or abs(r.side_local - s.sliced_local) > {{ currency_materiality_floor("if(r.entity != '', r.side_currency, s.slice_currency)") }}
   or abs(r.side_translated - s.sliced_translated) > {{ materiality_floor("if(r.entity != '', r.consolidation_group, s.consolidation_group)") }}
   {# a side on one side of the join only: dropped from the slices, or invented
      by them. Either way the apportionment base is wrong. #}
   or r.entity = ''
   or s.entity = ''
