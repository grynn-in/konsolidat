-- Every allocated slice the group view leaves out is listed, with its reason
-- (konsol#269 option E, final stage; refuse / report / never promote).
-- gold_cost_allocation_group_pnl holds an entity's allocated P&L only where the
-- consolidated trial balance line-consolidates the entity: method full or
-- proportional, a complete ownership chain, inside the ownership window. The
-- CTB excludes the rest on purpose (an associate held at equity is one line,
-- not its accounts; 'none' consolidates nothing; a period before the
-- acquisition or after the disposal is not the group's), and the view follows
-- it. That exclusion is a fact a reader of the group figure must see, so this
-- lists each allocated (scenario, entity, year, period) that is not in the view
-- and says why:
--   scenario not actual   the view translates the actual scenario (the CTB is
--                         the actuals' consolidation); a budget or forecast
--                         allocation is not in it (a follow-up stage over the
--                         consolidated budget);
--   outside window        the entity has ownership history for the group but
--                         none covering the period (gold_entity_ownership.
--                         outside_ownership_window);
--   method equity / none  not line-consolidated;
--   chain unresolved      an ownership link is missing for the period
--                         (assert_ownership_chain_complete fails the build);
--   in no group           the entity is in no consolidation group's ownership
--                         for the period, while the site declares at least one
--                         group (a site with no group has no group view and
--                         nothing to list).
-- The reasons are tested in the order outside window, chain unresolved, equity,
-- none: the resolution writes method none and chain 0 on a row outside the
-- window and method none on one with no resolved path, so an entity is named
-- for the cause, never for the method it was given as a consequence. The
-- must_flag fixture carries one slice per reason (konsol#757 review m3).
-- An entity the ownership consolidates but the CTB lacks is not here: that is
-- an error, assert_cost_allocation_group_pnl_entity_resolved.
-- Severity warn: nothing is wrong in the data; the figure is right and the
-- reader is told what it leaves out. The Group Allocated Profit and Loss report
-- names the same entities in its message.
-- Fixtures: dbt_project/test_fixtures/assert_cost_allocation_group_pnl_*.sql.
{{ config(severity='warn') }}
with scenarios as (
    select scenario_id, scenario_type, is_active
    from {{ source('epm_gold', 'scenario_definitions') }}
),

actual_scenarios as (
    select scenario_id from scenarios where scenario_type = 'actual' and is_active = 1
),

allocated as (
    select distinct scenario_id, data_area_id, fiscal_year, fiscal_period
    from {{ ref('gold_cost_allocation_pnl') }}
),

allocated_actual as (
    select scenario_id, data_area_id, fiscal_year, fiscal_period
    from allocated
    where scenario_id in (select scenario_id from actual_scenarios)
),

own as (
    select
        o.consolidation_group as consolidation_group,
        o.data_area_id as data_area_id,
        toUInt16(o.fiscal_year) as fiscal_year,
        toUInt8(o.fiscal_period) as fiscal_period,
        o.consolidation_method as consolidation_method,
        o.has_complete_chain as has_complete_chain,
        o.outside_ownership_window as outside_ownership_window
    from {{ ref('gold_entity_ownership') }} as o
),

group_roots as (
    select count() as n
    from {{ source('epm_gold', 'consolidation_groups') }}
    where data_area_id = ''
)

-- a scenario the view does not translate
select
    '' as consolidation_group,
    a.scenario_id as scenario_id,
    a.data_area_id as data_area_id,
    a.fiscal_year as fiscal_year,
    a.fiscal_period as fiscal_period,
    'scenario not actual: the group view translates the actual scenario only; a budget or forecast allocation is a follow-up stage over the consolidated budget' as reason
from allocated as a
where a.scenario_id not in (select scenario_id from actual_scenarios)

union all

-- in a group's ownership for the period, but not line-consolidated
select
    o.consolidation_group as consolidation_group,
    a.scenario_id as scenario_id,
    a.data_area_id as data_area_id,
    a.fiscal_year as fiscal_year,
    a.fiscal_period as fiscal_period,
    multiIf(
        o.outside_ownership_window = 1, 'outside the ownership window: the group did not hold the entity in this period',
        o.has_complete_chain = 0, 'ownership chain unresolved for the period (assert_ownership_chain_complete)',
        o.consolidation_method = 'equity', 'method equity: an associate is one line in the consolidation, not its accounts',
        o.consolidation_method = 'none', 'method none: the entity is not consolidated',
        'not line-consolidated') as reason
from allocated_actual as a
inner join own as o
    on o.data_area_id = a.data_area_id
    and o.fiscal_year = a.fiscal_year
    and o.fiscal_period = a.fiscal_period
where o.consolidation_method in ('equity', 'none')
   or o.has_complete_chain = 0

union all

-- in no group at all for the period, while the site declares a group
select
    '' as consolidation_group,
    a.scenario_id as scenario_id,
    a.data_area_id as data_area_id,
    a.fiscal_year as fiscal_year,
    a.fiscal_period as fiscal_period,
    'in no consolidation group for the period: the entity is in no group''s ownership, so no group view carries it' as reason
from allocated_actual as a
left anti join own as o
    on o.data_area_id = a.data_area_id
    and o.fiscal_year = a.fiscal_year
    and o.fiscal_period = a.fiscal_period
where (select n from group_roots) > 0
