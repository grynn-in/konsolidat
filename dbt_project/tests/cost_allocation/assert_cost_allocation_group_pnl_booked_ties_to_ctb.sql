-- The group view's booked P&L is the consolidated trial balance's (konsol#269
-- option E, final stage). gold_cost_allocation_group_pnl re-reads the CTB's
-- translation_rate, consolidation_method and ownership_pct for each entity and
-- period and multiplies the allocated P&L's booked amount by them, so for every
-- (group, entity, year, period, account) that both tables hold, the view's
-- booked amount summed over the slice's members must equal the CTB's
-- group_amount summed over its dimensions and partners: the same local amount
-- at the same rate times the same share (1.0 for full, the operator's share for
-- proportional). This pins the rate and the share at once, on real rows: a
-- view that picked the closing rate for an average account, or 100% for a
-- joint operation, fails here.
-- Where both exist: an account the CTB does not hold for the entity and period
-- (a declared allocation account no trial balance row ever touched) has nothing
-- to tie to and takes the entity-period rate by its declared fx_method
-- (rate_source 'entity_period'); the hand table pins that case.
-- Per allocation dimension: the view holds one row set per dimension a run
-- allocates on, each the whole booked P&L of the slice, so each dimension's
-- sum is compared to the CTB total on its own, never both added together.
-- Why a Closing-type period is left out: the year-end close rows there carry
-- the close's adjustment in retranslation_amount (konsolidat#259), so the CTB's
-- translated sum of a P&L account is not local x rate in that period; the
-- period type comes from the declared calendar (epm_staging.fiscal_periods).
-- Within materiality_floor(): Float64 on both sides.
-- Rows returned are violations: the key, both sums and the difference.
-- Fixtures: dbt_project/test_fixtures/assert_cost_allocation_group_pnl_*.sql.
{{ config(severity='error') }}
with model_side as (
    select
        consolidation_group,
        data_area_id,
        fiscal_year,
        fiscal_period,
        allocation_dimension,
        main_account,
        sum(booked_amount) as model_booked
    from {{ ref('gold_cost_allocation_group_pnl') }}
    group by consolidation_group, data_area_id, fiscal_year, fiscal_period, allocation_dimension, main_account
),

ctb_side as (
    select
        c.consolidation_group as consolidation_group,
        c.data_area_id as data_area_id,
        toUInt16(c.fiscal_year) as fiscal_year,
        toUInt8(c.fiscal_period) as fiscal_period,
        c.main_account as main_account,
        sum(c.group_amount) as ctb_booked
    from {{ ref('gold_consolidated_trial_balance') }} as c
    group by consolidation_group, data_area_id, fiscal_year, fiscal_period, main_account
),

closing_periods as (
    select toUInt16(fiscal_year) as fiscal_year, toUInt8(fiscal_period) as fiscal_period
    from {{ source('epm_staging', 'fiscal_periods') }}
    where period_type = 'Closing'
)

select
    m.consolidation_group as consolidation_group,
    m.data_area_id as data_area_id,
    m.fiscal_year as fiscal_year,
    m.fiscal_period as fiscal_period,
    m.allocation_dimension as allocation_dimension,
    m.main_account as main_account,
    m.model_booked as model_booked,
    c.ctb_booked as ctb_booked,
    abs(m.model_booked - c.ctb_booked) as difference
from model_side as m
inner join ctb_side as c
    on c.consolidation_group = m.consolidation_group
    and c.data_area_id = m.data_area_id
    and c.fiscal_year = m.fiscal_year
    and c.fiscal_period = m.fiscal_period
    and c.main_account = m.main_account
where abs(m.model_booked - c.ctb_booked) > {{ materiality_floor() }}
  and (m.fiscal_year, m.fiscal_period) not in (select fiscal_year, fiscal_period from closing_periods)
