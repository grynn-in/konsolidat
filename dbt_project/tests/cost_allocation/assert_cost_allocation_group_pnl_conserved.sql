-- The group view conserves the group's P&L (konsol#269 option E, final stage;
-- option A under the standing rule, 5 Dec 2026). gold_cost_allocation_group_pnl
-- translates each entity's allocated P&L into the group's currency at the rate
-- and share the consolidated trial balance applies to that entity and period.
-- Within one entity and period the allocation lines net to zero in entity
-- currency (assert_cost_allocation_pnl_conserved), every row of the entity and
-- period carries one share, and every account a run touches translates at the
-- CTB's rate for that account; so when the touched accounts share one rate the
-- translated allocated amounts of a (group, scenario, year, period, dimension)
-- sum to zero, and the group total is the same before and after the allocation.
-- Asserted within materiality_floor(): the amounts are Float64 products of a
-- Decimal and a rate, as the CTB's are.
-- Rows returned are violations, one per slice, with the sum that is not zero,
-- the distinct rates of the accounts the runs touched and the entities. The one
-- way a shipped build fails this is a run whose pool accounts and allocation
-- account the chart declares at different rates (average against closing): the
-- sent and received legs then translate differently and the difference is a
-- translation residual the view does not invent a line for. The row names the
-- rates, so the reader sees the cause; the fix is the chart's declaration, or
-- a pool kept to one rate.
-- Fixtures: dbt_project/test_fixtures/assert_cost_allocation_group_pnl_*.sql.
{{ config(severity='error') }}
select
    consolidation_group,
    scenario_id,
    fiscal_year,
    fiscal_period,
    allocation_dimension,
    sum(allocated_amount) as allocated_total,
    arraySort(groupUniqArrayIf(translation_rate, allocated_local != 0)) as rates_of_touched_accounts,
    arraySort(groupUniqArrayIf(data_area_id, allocated_local != 0)) as entities
from {{ ref('gold_cost_allocation_group_pnl') }}
group by consolidation_group, scenario_id, fiscal_year, fiscal_period, allocation_dimension
having abs(sum(allocated_amount)) > {{ materiality_floor() }}
