-- An allocated entity the group consolidates is in the group view, or named
-- (konsol#269 option E, final stage; refuse / report / never promote).
-- gold_cost_allocation_group_pnl takes each entity's rate, method and share
-- from the consolidated trial balance rows of that entity and period, so an
-- entity with allocated P&L rows that has no CTB row has nothing to translate
-- with. The view emits no row for it rather than a rate it invents; this test
-- names every such case so it cannot be missed:
--   1. an actual-scenario (entity, period) with allocated P&L rows that
--      gold_entity_ownership line-consolidates into a group (method full or
--      proportional, complete chain) but for which the CTB holds no row in that
--      group and period: the consolidation was not built for the period, a
--      scoped build left the slice out, or its rate was missing (the CTB build
--      itself stops on that: assert_every_translated_currency_has_a_governed_rate);
--   2. an account the chart declares at the historical rate, allocated for an
--      entity and period the CTB holds, but with no CTB row for the account: the
--      historical rate is an as-of tranche the CTB row carries, and the view
--      does not re-read the tranches, so the account cannot be translated. A
--      P&L account declared historical is itself a chart error worth seeing.
-- Equity-method and non-consolidated entities, incomplete chains and periods
-- outside the ownership window are not errors here: they are excluded by the
-- CTB on purpose and assert_cost_allocation_group_pnl_excluded_named lists them.
-- Only actual scenarios: the view translates the actual scenario (the CTB is
-- the actuals' consolidation); other scenarios are listed by that same test.
-- Rows returned are violations: group, scenario, entity, period, the account
-- (blank for case 1) and the problem.
-- Fixtures: dbt_project/test_fixtures/assert_cost_allocation_group_pnl_*.sql.
{{ config(severity='error') }}
with actual_scenarios as (
    select scenario_id
    from {{ source('epm_gold', 'scenario_definitions') }}
    where scenario_type = 'actual' and is_active = 1
),

pnl_actual as (
    select distinct scenario_id, data_area_id, fiscal_year, fiscal_period, main_account
    from {{ ref('gold_cost_allocation_pnl') }}
    where scenario_id in (select scenario_id from actual_scenarios)
),

allocated as (
    select distinct scenario_id, data_area_id, fiscal_year, fiscal_period
    from pnl_actual
),

own as (
    select
        o.consolidation_group as consolidation_group,
        o.data_area_id as data_area_id,
        toUInt16(o.fiscal_year) as fiscal_year,
        toUInt8(o.fiscal_period) as fiscal_period,
        o.consolidation_method as consolidation_method,
        o.has_complete_chain as has_complete_chain
    from {{ ref('gold_entity_ownership') }} as o
),

ctb_entity_periods as (
    select distinct
        c.consolidation_group as consolidation_group,
        c.data_area_id as data_area_id,
        toUInt16(c.fiscal_year) as fiscal_year,
        toUInt8(c.fiscal_period) as fiscal_period
    from {{ ref('gold_consolidated_trial_balance') }} as c
),

ctb_accounts as (
    select distinct
        c.consolidation_group as consolidation_group,
        c.data_area_id as data_area_id,
        toUInt16(c.fiscal_year) as fiscal_year,
        toUInt8(c.fiscal_period) as fiscal_period,
        c.main_account as main_account
    from {{ ref('gold_consolidated_trial_balance') }} as c
),

historical_accounts as (
    select main_account_id
    from {{ ref('silver_main_accounts') }}
    where fx_method = 'historical'
)

-- 1. consolidated by ownership, no consolidated row to take the rate from
select
    o.consolidation_group as consolidation_group,
    a.scenario_id as scenario_id,
    a.data_area_id as data_area_id,
    a.fiscal_year as fiscal_year,
    a.fiscal_period as fiscal_period,
    '' as main_account,
    'the entity is line-consolidated into the group for this period, but the consolidated trial balance holds no row for it: no rate or share to translate with (the consolidation was not built for the period, or a scoped build left it out)' as problem
from allocated as a
inner join own as o
    on o.data_area_id = a.data_area_id
    and o.fiscal_year = a.fiscal_year
    and o.fiscal_period = a.fiscal_period
where o.consolidation_method not in ('equity', 'none')
  and o.has_complete_chain = 1
  and (o.consolidation_group, a.data_area_id, a.fiscal_year, a.fiscal_period)
      not in (select consolidation_group, data_area_id, fiscal_year, fiscal_period from ctb_entity_periods)

union all

-- 2. a historical-rate account with no consolidated row of its own
select
    k.consolidation_group as consolidation_group,
    p.scenario_id as scenario_id,
    p.data_area_id as data_area_id,
    p.fiscal_year as fiscal_year,
    p.fiscal_period as fiscal_period,
    p.main_account as main_account,
    'the chart declares this account at the historical rate and the consolidated trial balance holds no row for it in this period: its as-of rate cannot be read, so the account is not translated' as problem
from pnl_actual as p
inner join ctb_entity_periods as k
    on k.data_area_id = p.data_area_id
    and k.fiscal_year = p.fiscal_year
    and k.fiscal_period = p.fiscal_period
where p.main_account in (select main_account_id from historical_accounts)
  and (k.consolidation_group, p.data_area_id, p.fiscal_year, p.fiscal_period, p.main_account)
      not in (select consolidation_group, data_area_id, fiscal_year, fiscal_period, main_account from ctb_accounts)
