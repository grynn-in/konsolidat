{{
    config(
        engine='MergeTree()',
        order_by='(consolidation_group, scenario_id, data_area_id, fiscal_year, fiscal_period, allocation_dimension, member, main_account)'
    )
}}

-- The allocated P&L by department at group level (konsol#269 option E, final
-- stage; option A, chosen under the standing rule on 5 Dec 2026: an overlay
-- beside the consolidated P&L, the statutory consolidation untouched). One row
-- per (consolidation group, scenario, entity, year, period, allocation
-- dimension, member, account): the entity's allocated P&L
-- (gold_cost_allocation_pnl: booked, allocated, after, in entity currency)
-- translated into the group's currency at the rate, and carried at the share,
-- that gold_consolidated_trial_balance (the CTB) already applies to that entity
-- and period. The Group Allocated Profit and Loss report and the Excel Dataset
-- allocated_group_pnl read it.
--
-- Rate, method and share are READ BACK from the CTB, never recomputed:
--   * the CTB carries on every row translation_rate (chosen per account by the
--     chart's fx_method: average, the as-of historical tranche, else closing;
--     1.0 for a same-currency entity), closing_rate, average_rate, ownership_pct,
--     consolidation_method and reporting_currency (macros/consolidation_core.sql,
--     `rated`), and group_amount = translated x (ownership_pct if proportional
--     else 1.0) (`consolidated`; konsolidat#204 (a), konsol#117 pairs 2 and 3).
--   * Per (group, entity, year, period): any() of those facts, which the core
--     sets once per entity spine row (entity_spine), so any() is the one value.
--   * Per (group, entity, year, period, account): any(translation_rate) of the
--     CTB rows of that account -> rate_source 'account'. An account the CTB does
--     not hold for the entity and period (a Declared Allocation Account that no
--     trial balance row ever touched) takes the entity-period's Average or
--     Closing rate by the account's declared fx_method, the core's own rule
--     applied to the core's own rates -> rate_source 'entity_period'. An account
--     declared historical with no CTB row has no tranche to read and is left
--     out; assert_cost_allocation_group_pnl_entity_resolved names it.
--   * group_share = 1.0 for 'full', ownership_pct for 'proportional': the CTB's
--     factor. 'equity', 'none', an unresolved chain and a period outside the
--     ownership window have no CTB row, so the entity has no row here either;
--     assert_cost_allocation_group_pnl_excluded_named lists them, and an entity
--     the ownership consolidates but the CTB lacks is an error, named by
--     assert_cost_allocation_group_pnl_entity_resolved.
--
-- Groups: one row set per consolidation_group the CTB consolidates the entity
-- into (the core's per-ancestor fan-out), so an entity in two hierarchies is in
-- both groups' views, each in that group's currency at that group's share.
-- Scenario: the actual scenario (epm_gold.scenario_definitions, type actual and
-- active; the id the scenario trial balance stamps on the actuals). The CTB is
-- the actuals' consolidation; a budget or forecast allocation is listed by the
-- excluded_named test and is a follow-up stage over the consolidated budget.
--
-- Dimension columns: the stage C shape. A K.EPM read binds a dimension argument
-- to a column named after the dimension, so besides `member` and
-- `allocation_dimension` the table carries one column per budget dimension
-- (get_budget_dimensions(), the set the lines were computed on): the row's own
-- dimension carries the member ('' = Unassigned stays '', konsol#111), every
-- other is NULL, and no dimension is named here
-- (assert_cost_allocation_group_pnl_member_on_own_dimension pins it). With zero
-- budget dimensions the loop emits nothing and the table still builds.
--
-- Amounts: booked_local / allocated_local / after_local are the entity's,
-- Decimal(38,16), copied. booked_amount / allocated_amount / after_amount are
-- the group's: local x translation_rate x group_share, Float64 as the CTB's
-- translated amounts are, and named after konsol's Measures (a K.EPM read builds
-- sum(<measure name>)). Per entity and period the allocation lines net to zero
-- in entity currency (assert_cost_allocation_pnl_conserved); translated at one
-- rate per account and one share, they net to zero here too when the touched
-- accounts share a rate, so the group total is unchanged
-- (assert_cost_allocation_group_pnl_conserved, within materiality_floor()), and
-- booked ties to the CTB's group_amount account by account
-- (assert_cost_allocation_group_pnl_booked_ties_to_ctb).
--
-- join_use_nulls=0: the two LEFT JOINs below carry presence flags
-- (has_account_rate; the chart's fx_method reads '' on a miss, which is the
-- closing rate, as the core treats an undeclared account). The entity-period
-- facts are an INNER JOIN on purpose: an entity the CTB does not consolidate
-- gets no row, and the two tests above say which and why.
-- Fixtures: dbt_project/test_fixtures/assert_cost_allocation_group_pnl_*.sql.

{%- set dims = get_budget_dimensions() %}

with actual_scenarios as (
    select scenario_id
    from {{ source('epm_gold', 'scenario_definitions') }}
    where scenario_type = 'actual' and is_active = 1
),

pnl as (
    select
        p.scenario_id as scenario_id,
        p.data_area_id as data_area_id,
        p.fiscal_year as fiscal_year,
        p.fiscal_period as fiscal_period,
        p.allocation_dimension as allocation_dimension,
        p.member as member,
        p.main_account as main_account,
        p.currency as currency,
        p.booked as booked,
        p.allocated as allocated,
        p.after as after,
        p.runs as runs
    from {{ ref('gold_cost_allocation_pnl') }} as p
    where p.scenario_id in (select scenario_id from actual_scenarios)
),

allocated_periods as (
    select distinct data_area_id, fiscal_year, fiscal_period
    from pnl
),

-- the CTB rows of the allocated entities and periods, keyed as the allocated
-- P&L keys its periods (UInt16 year, UInt8 period)
ctb as (
    select
        c.consolidation_group as consolidation_group,
        c.data_area_id as data_area_id,
        toUInt16(c.fiscal_year) as fiscal_year,
        toUInt8(c.fiscal_period) as fiscal_period,
        c.main_account as main_account,
        c.reporting_currency as reporting_currency,
        c.ownership_pct as ownership_pct,
        c.consolidation_method as consolidation_method,
        c.closing_rate as closing_rate,
        c.average_rate as average_rate,
        c.translation_rate as translation_rate
    from {{ ref('gold_consolidated_trial_balance') }} as c
    where (c.data_area_id, toUInt16(c.fiscal_year), toUInt8(c.fiscal_period))
          in (select data_area_id, fiscal_year, fiscal_period from allocated_periods)
),

-- the facts the core sets once per (group, entity, period)
ctb_entity_period as (
    select
        consolidation_group,
        data_area_id,
        fiscal_year,
        fiscal_period,
        any(reporting_currency) as group_currency,
        any(ownership_pct) as ownership_pct,
        any(consolidation_method) as consolidation_method,
        any(closing_rate) as closing_rate,
        any(average_rate) as average_rate
    from ctb
    group by consolidation_group, data_area_id, fiscal_year, fiscal_period
),

-- the rate the core applied to each account it holds
ctb_account_rate as (
    select
        consolidation_group,
        data_area_id,
        fiscal_year,
        fiscal_period,
        main_account,
        toFloat64(any(assumeNotNull(translation_rate))) as account_rate,
        toUInt8(1) as has_account_rate
    from ctb
    where translation_rate is not null
    group by consolidation_group, data_area_id, fiscal_year, fiscal_period, main_account
),

chart as (
    select main_account_id, fx_method
    from {{ ref('silver_main_accounts') }}
),

-- every allocated row, once per group that consolidates its entity in its period
fanned as (
    select
        g.consolidation_group as consolidation_group,
        p.scenario_id as scenario_id,
        p.data_area_id as data_area_id,
        p.fiscal_year as fiscal_year,
        p.fiscal_period as fiscal_period,
        p.allocation_dimension as allocation_dimension,
        p.member as member,
        p.main_account as main_account,
        p.currency as currency,
        g.group_currency as group_currency,
        g.consolidation_method as consolidation_method,
        g.ownership_pct as ownership_pct,
        if(g.consolidation_method = 'proportional', g.ownership_pct, 1.0) as group_share,
        g.closing_rate as closing_rate,
        g.average_rate as average_rate,
        p.booked as booked,
        p.allocated as allocated,
        p.after as after,
        p.runs as runs
    from pnl as p
    inner join ctb_entity_period as g
        on g.data_area_id = p.data_area_id
        and g.fiscal_year = p.fiscal_year
        and g.fiscal_period = p.fiscal_period
),

rated as (
    select
        f.consolidation_group as consolidation_group,
        f.scenario_id as scenario_id,
        f.data_area_id as data_area_id,
        f.fiscal_year as fiscal_year,
        f.fiscal_period as fiscal_period,
        f.allocation_dimension as allocation_dimension,
        f.member as member,
        f.main_account as main_account,
        f.currency as currency,
        f.group_currency as group_currency,
        f.consolidation_method as consolidation_method,
        f.ownership_pct as ownership_pct,
        f.group_share as group_share,
        f.booked as booked,
        f.allocated as allocated,
        f.after as after,
        f.runs as runs,
        multiIf(
            ar.has_account_rate = 1, ar.account_rate,
            ma.fx_method = 'historical', toFloat64(0),
            ma.fx_method = 'average', f.average_rate,
            f.closing_rate) as translation_rate,
        multiIf(
            ar.has_account_rate = 1, 'account',
            ma.fx_method = 'historical', 'unresolved',
            'entity_period') as rate_source
    from fanned as f
    left join ctb_account_rate as ar
        on ar.consolidation_group = f.consolidation_group
        and ar.data_area_id = f.data_area_id
        and ar.fiscal_year = f.fiscal_year
        and ar.fiscal_period = f.fiscal_period
        and ar.main_account = f.main_account
    left join chart as ma
        on ma.main_account_id = f.main_account
)

select
    consolidation_group,
    scenario_id,
    data_area_id,
    fiscal_year,
    fiscal_period,
    allocation_dimension,
    member,
    main_account,
    {%- for d in dims %}
    if(allocation_dimension = '{{ d.name }}', member, NULL) as {{ d.name }},
    {%- endfor %}
    currency,
    group_currency,
    consolidation_method,
    ownership_pct,
    group_share,
    translation_rate,
    rate_source,
    booked as booked_local,
    allocated as allocated_local,
    after as after_local,
    toFloat64(booked) * translation_rate * group_share as booked_amount,
    toFloat64(allocated) * translation_rate * group_share as allocated_amount,
    toFloat64(after) * translation_rate * group_share as after_amount,
    runs
from rated
-- a historical-rate account with no CTB row: named by
-- assert_cost_allocation_group_pnl_entity_resolved, never translated at 0
where rate_source != 'unresolved'
