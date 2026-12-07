{{ config(severity='warn') }}

{# konsol#552 step 1. Decision: Deepak Pai, 18 Nov 2026 C (Follow ownership). Q8 a (a re-entry inside the same Cycle year is
   out of step 1 and is named here), decided under the standing rule on 5 Dec 2026 (not Deepak's own pick).

   Under 'Follow ownership' an entity that has left the group is not consolidated after its exit. The budget fact is
   not told: a planner can still enter rows for the entity in periods after the exit. consolidation_core joins every
   source row to gold_budget_entity_ownership on (entity, year, period) with an INNER join (macros/consolidation_core.sql,
   entity_ownership), so a period in which the entity has no live ownership row loses its rows there, in every group.
   Nothing fails. This test names them.

   One row per (group, scenario, cycle, layer, entity, fiscal_year) where
     1. the group root reads exactly 'Follow ownership';
     2. an approved Cycle's budget fact (gold_spread_budget joined to epm_staging.budget_cycles, the Cycle's own year)
        has non-zero rows for the entity in a period at or after the exit's first period out
        (out_fiscal_year / out_fiscal_period in gold_budget_ownership_exits), in which the entity has no live row in
        gold_budget_entity_ownership for that group (a complete chain, method not equity or none).
   first_period_after_exit is the first such period; periods lists them all.
   A re-entry (the entity is live in that group again, later in the same year) is named with its own reason: the
   periods before it are still dropped, and the periods after it are consolidated as ownership says; handling that is
   not step 1.

   konsol#660 B1, task T7: a period the entity IS in gold_budget_entity_ownership with a complete chain at method 'equity'
   (a stake kept) has its own reason, held_at_equity: "held at equity: no budget pick-up until konsol#660 B2". It wins over
   the re-entry reason. reason is one of held_at_equity, reentry, rows_after_exit.
   Fixtures: dbt_project/test_fixtures/assert_budget_rows_after_exit_named.must_flag.sql (flags 3) and
   .retained_equity.must_flag.sql (flags 1, reason=held_at_equity). IN with a tuple,
   never a LEFT JOIN null test (join_use_nulls=0). #}
with root as (
    select consolidation_group
    from {{ source('epm_gold', 'consolidation_groups') }}
    where data_area_id = ''
    group by consolidation_group
    having any(budget_exit_treatment) = 'Follow ownership'
),

fact as (
    select distinct
        f.scenario_id as scenario_id,
        f.cycle as cycle,
        f.layer as layer,
        f.data_area_id as data_area_id,
        toUInt16(f.fiscal_year) as fiscal_year,
        toUInt16(f.fiscal_period) as fiscal_period
    from {{ ref('gold_spread_budget') }} as f
    inner join {{ source('epm_staging', 'budget_cycles') }} as bc
        on bc.name = f.cycle
        and toUInt16(bc.fiscal_year) = toUInt16(f.fiscal_year)
    where f.period_amount != 0
),

live_periods as (
    select distinct
        consolidation_group,
        data_area_id,
        toUInt16(fiscal_year) as fiscal_year,
        toUInt16(fiscal_period) as fiscal_period
    from {{ ref('gold_budget_entity_ownership') }}
    where has_complete_chain = 1
      and consolidation_method not in ('equity', 'none')
),

exits as (
    select distinct
        consolidation_group,
        data_area_id,
        toUInt16(out_fiscal_year) as out_fiscal_year,
        toUInt16(out_fiscal_period) as out_fiscal_period
    from {{ ref('gold_budget_ownership_exits') }}
    where consolidation_group in (select consolidation_group from root)
),

lost as (
    select distinct
        x.consolidation_group as consolidation_group,
        f.scenario_id as scenario_id,
        f.cycle as cycle,
        f.layer as layer,
        f.data_area_id as data_area_id,
        f.fiscal_year as fiscal_year,
        f.fiscal_period as fiscal_period,
        (x.consolidation_group, f.data_area_id, f.fiscal_year, f.fiscal_period)
            in (select consolidation_group, data_area_id, fiscal_year, fiscal_period from equity_periods) as at_equity
    from exits as x
    inner join fact as f on f.data_area_id = x.data_area_id
    where (f.fiscal_year, f.fiscal_period) >= (x.out_fiscal_year, x.out_fiscal_period)
      and (x.consolidation_group, f.data_area_id, f.fiscal_year, f.fiscal_period)
          not in (select consolidation_group, data_area_id, fiscal_year, fiscal_period from live_periods)
),

{# the periods an entity is held at equity (a stake kept): its rows there are dropped for a different reason #}
equity_periods as (
    select distinct
        consolidation_group,
        data_area_id,
        toUInt16(fiscal_year) as fiscal_year,
        toUInt16(fiscal_period) as fiscal_period
    from {{ ref('gold_budget_entity_ownership') }}
    where has_complete_chain = 1
      and consolidation_method = 'equity'
),

{# lost periods with an entity live again in the same group and year, later #}
reentered as (
    select distinct l.consolidation_group, l.data_area_id, l.fiscal_year
    from lost as l
    inner join live_periods as lp
        on lp.consolidation_group = l.consolidation_group
        and lp.data_area_id = l.data_area_id
        and lp.fiscal_year = l.fiscal_year
    where lp.fiscal_period > l.fiscal_period
),

named as (
    select
        consolidation_group,
        scenario_id,
        cycle,
        layer,
        data_area_id,
        fiscal_year,
        min(fiscal_period) as first_period_after_exit,
        max(at_equity) as held_at_equity,
        arrayStringConcat(arrayMap(p -> toString(p), arraySort(groupUniqArray(fiscal_period))), ', ') as periods
    from lost
    group by consolidation_group, scenario_id, cycle, layer, data_area_id, fiscal_year
)

select
    consolidation_group,
    scenario_id,
    cycle,
    layer,
    data_area_id,
    fiscal_year,
    first_period_after_exit,
    periods,
    (consolidation_group, data_area_id, fiscal_year) in (select consolidation_group, data_area_id, fiscal_year from reentered)
        as is_reentry,
    multiIf(held_at_equity = 1, 'held_at_equity',
        (consolidation_group, data_area_id, fiscal_year) in (select consolidation_group, data_area_id, fiscal_year from reentered),
        'reentry', 'rows_after_exit') as reason,
    concat(
        'group ', consolidation_group, ', entity ', data_area_id, ', scenario ', scenario_id, ', cycle ', cycle,
        ', layer ', layer, ', FY', toString(fiscal_year), ': budget rows in period(s) ', periods,
        ' (first ', toString(first_period_after_exit), ') are after the entity left the group under Follow ownership. ',
        'The build does not consolidate them: ', data_area_id, ' has no ownership in ', consolidation_group,
        ' in those periods, so the consolidation drops the rows.',
        multiIf(held_at_equity = 1,
            ' Reason: held at equity: no budget pick-up until konsol#660 B2.',
            (consolidation_group, data_area_id, fiscal_year) in (select consolidation_group, data_area_id, fiscal_year from reentered),
            ' Reason: re-entry inside the Cycle year is not handled (konsol#552 step 1).',
            ' Reason: rows entered after the exit.')
    ) as message
from named
order by consolidation_group, scenario_id, cycle, layer, data_area_id, fiscal_year
