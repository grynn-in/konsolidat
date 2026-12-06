-- The year-end close nets the group view's booked P&L to zero (konsol#757
-- review M2; konsolidat#259-1, decided by Deepak Pai, 6 Oct 2026: the close
-- moves amounts already translated, so it creates no exchange difference).
-- A year of moving average rates books 1,000 at 1.1 in P1 and 1,000 at 1.3 in
-- P2 (2,400 in group currency); the Closing period reverses the key's 2,000
-- at that period's rate, 1.0. Translated as activity the reversal would be
-- -2,000 and the year would close 400 short, a difference that is no one's
-- exchange gain. gold_cost_allocation_group_pnl applies the CTB's close rule
-- to its own rows (close_adjustment = the year's local so far x the close
-- row's rate - the year's translated so far), so the close row carries -2,400
-- and the key's booked amount summed through the Closing period is 0, exactly
-- as the CTB's group_amount is for the account.
-- Checked per (group, scenario, entity, year, dimension, member, account)
-- that has a row in a Closing-type period (epm_staging.fiscal_periods): the
-- sum of booked_amount over the year's periods up to and including that one,
-- within materiality_floor(). Booked only: an allocation line is never
-- reversed by the close (no run posts in a Closing period), so allocated and
-- after keep the year's reallocation on each member, which is the view's
-- purpose; across the members they net to 0 in every period
-- (assert_cost_allocation_group_pnl_conserved).
-- Fixture-only (var fixture_only_tests, passed by scripts/fixture_gate.py to a
-- fixture that names the test): on a site the identity does not hold where
-- the share changed within the year (a proportional entity's operator share),
-- where a deal period was pro-rated (the fraction cut the deal period, the
-- close reverses the whole local year: the fully consolidated statement moves
-- that remainder to retained earnings in the deal journals), or where a
-- Closing period holds postings other than the close. booked_ties_to_ctb
-- holds the close row to the CTB on every site. Rows returned are violations.
-- Fixtures: dbt_project/test_fixtures/assert_cost_allocation_group_pnl_booked_ties_to_ctb.year_end_close.sql.
{{ config(enabled=var('fixture_only_tests', false)) }}
with closing_periods as (
    select toUInt16(fiscal_year) as fiscal_year, toUInt8(fiscal_period) as fiscal_period
    from {{ source('epm_staging', 'fiscal_periods') }}
    where period_type = 'Closing'
),

closed_keys as (
    select distinct
        consolidation_group, scenario_id, data_area_id, fiscal_year, allocation_dimension, member, main_account,
        fiscal_period as closing_period
    from {{ ref('gold_cost_allocation_group_pnl') }}
    where (fiscal_year, fiscal_period) in (select fiscal_year, fiscal_period from closing_periods)
)

select
    k.consolidation_group as consolidation_group,
    k.scenario_id as scenario_id,
    k.data_area_id as data_area_id,
    k.fiscal_year as fiscal_year,
    k.closing_period as closing_period,
    k.allocation_dimension as allocation_dimension,
    k.member as member,
    k.main_account as main_account,
    sum(v.booked_amount) as booked_through_close
from closed_keys as k
inner join {{ ref('gold_cost_allocation_group_pnl') }} as v
    on v.consolidation_group = k.consolidation_group
    and v.scenario_id = k.scenario_id
    and v.data_area_id = k.data_area_id
    and v.fiscal_year = k.fiscal_year
    and v.allocation_dimension = k.allocation_dimension
    and v.member = k.member
    and v.main_account = k.main_account
where v.fiscal_period <= k.closing_period
group by k.consolidation_group, k.scenario_id, k.data_area_id, k.fiscal_year, k.closing_period,
         k.allocation_dimension, k.member, k.main_account
having abs(sum(v.booked_amount)) > {{ materiality_floor() }}
