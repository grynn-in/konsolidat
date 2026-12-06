-- Every allocated P&L row carries the entity's declared currency, never a blank
-- (konsol#754, prerequisite of the allocation group view, konsol#269 option E).
-- The group view translates each entity's allocated P&L into the group currency,
-- so every row of gold_cost_allocation_pnl has to say what currency it is in.
-- Until konsol#754 the model took a slice's currency from its trial-balance rows
-- (max(currency) over the slice), and a slice with no trial-balance row (a run
-- frozen at approval whose period's trial balance has since gone) got '': in
-- review of konsol#744 that blank counted as a second currency and refused a
-- single-entity hierarchy read. The model now takes the currency from the
-- entity's declared functional currency (silver_entity_currencies, the one
-- answer for the books an entity keeps, konsol#110), the same source the
-- consolidation chain and gold_scenario_trial_balance's GL branch read, so the
-- trial balance's presence no longer decides whether a row has a currency.
-- The model LEFT JOINs that table, and join_use_nulls=0 fills an entity with no
-- currency row with ''. That default is not a fallback: this test names every
-- such slice, so an allocated P&L for an entity that declares no currency
-- (konsol#328 refuses its trial balance at intake) cannot sit in the table
-- unmarked. One row per (scenario, entity, year, period, dimension) with
-- blank-currency rows, and their count. Error severity: the group view would
-- translate nothing, or the wrong thing.
-- Fixtures: dbt_project/test_fixtures/assert_cost_allocation_pnl_currency_declared*.sql.
{{ config(severity='error') }}
select
    scenario_id,
    data_area_id,
    fiscal_year,
    fiscal_period,
    allocation_dimension,
    count() as n_rows
from {{ ref('gold_cost_allocation_pnl') }}
where currency = ''
group by scenario_id, data_area_id, fiscal_year, fiscal_period, allocation_dimension
