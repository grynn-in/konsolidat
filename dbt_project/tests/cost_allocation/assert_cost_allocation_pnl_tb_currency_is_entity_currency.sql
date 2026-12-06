-- The trial balance an allocated P&L slice books is in the entity's declared
-- currency (konsol#754). gold_cost_allocation_pnl stamps every row of a slice
-- with the entity's functional currency (silver_entity_currencies, konsol#110)
-- and sums the slice's trial-balance amounts as `booked` without reading their
-- currency. That is right only while the trial balance IS in that currency,
-- which konsol enforces at intake (the TB declares its currency and a trial
-- balance in another currency is refused, Deepak Pai, 18 Sep 2026) and the
-- warehouse backstops on the scenario fact (assert_scenario_tb_currency_declared,
-- assert_budget_currency_is_entity_currency). This is the backstop on the
-- allocation side: for every (scenario, entity, year, period) the allocated P&L
-- holds, each currency its scenario trial-balance rows carry is compared with
-- the entity's, and a currency that differs is named, with its row count. It
-- is never picked or netted silently: the model has no rule for choosing
-- between two currencies, so the build stops and someone decides.
-- LEFT JOIN on purpose: join_use_nulls=0 fills an entity with no currency row
-- with '', and that is itself the fault named here (a trial balance for an
-- entity that declares no currency; assert_cost_allocation_pnl_currency_declared
-- names the blank rows of the model). A blank trial-balance currency against a
-- blank entity currency is not named here; assert_scenario_tb_currency_declared
-- names the blank row on the fact.
-- One row per (scenario, entity, year, period, trial-balance currency) with the
-- entity's currency. Error severity, as the TB-currency rule is everywhere else:
-- the booked amounts would be in a currency the row does not declare.
-- Fixtures: dbt_project/test_fixtures/assert_cost_allocation_pnl_tb_currency_is_entity_currency*.sql.
{{ config(severity='error') }}
with slices as (
    select distinct scenario_id, data_area_id, fiscal_year, fiscal_period
    from {{ ref('gold_cost_allocation_pnl') }}
),

tb as (
    select
        scenario_id,
        data_area_id,
        fiscal_year,
        fiscal_period,
        currency as tb_currency,
        count() as n_rows
    from {{ ref('gold_scenario_trial_balance') }}
    where (scenario_id, data_area_id, fiscal_year, fiscal_period)
          in (select scenario_id, data_area_id, fiscal_year, fiscal_period from slices)
    group by scenario_id, data_area_id, fiscal_year, fiscal_period, currency
)

select
    t.scenario_id as scenario_id,
    t.data_area_id as data_area_id,
    t.fiscal_year as fiscal_year,
    t.fiscal_period as fiscal_period,
    t.tb_currency as tb_currency,
    e.accounting_currency as entity_currency,
    t.n_rows as n_rows
from tb as t
left join {{ ref('silver_entity_currencies') }} as e
    on e.data_area_id = t.data_area_id
where t.tb_currency != e.accounting_currency
