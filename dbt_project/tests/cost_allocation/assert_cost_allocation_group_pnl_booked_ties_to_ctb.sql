-- The group view's booked P&L is the group's consolidated P&L (konsol#269
-- option E, final stage). gold_cost_allocation_group_pnl re-reads the CTB's
-- translation_rate, consolidation_method and ownership_pct for each entity and
-- period and multiplies the allocated P&L's booked amount by them, so for every
-- (group, entity, year, period, account) that both tables hold, the view's
-- booked amount summed over the slice's members must equal what the group
-- reports for the account: the CTB's group_amount summed over its dimensions
-- and partners, plus the deal journals' pro-rating lines of the period (the
-- same local amount at the same rate times the same share, 1.0 for full and
-- the operator's share for proportional, times the fraction of the period the
-- group held the entity). This pins the rate, the share and the fraction at
-- once, on real rows: a view that picked the closing rate for an average
-- account, 100% for a joint operation, or the whole period for an entity sold
-- on the 20th, fails here.
-- The pro-rating lines (konsol#757 review M1): under 'Pro-rate by days' the
-- consolidation removes the P&L of the days the group did not hold the entity
-- downstream of the CTB, in gold_acquisition_adjustments (adjustment_type
-- pnl_proration) and gold_business_disposal_journal (line 105, account_role
-- post_disposal_pnl), and gold_fully_consolidated_tb carries CTB + journals.
-- The view applies the same fraction (period_fraction, read from the journals'
-- deal dates), so its booked amount ties to CTB + lines, never to the CTB's
-- whole-period amount. Outside a deal period both journals hold no line and
-- the sum is the CTB's group_amount.
-- Where both exist: an account the CTB does not hold for the entity and period
-- (a declared allocation account no trial balance row ever touched) has nothing
-- to tie to and takes the entity-period rate by its declared fx_method
-- (rate_source 'entity_period'); the hand table pins that case.
-- Per allocation dimension: the view holds one row set per dimension a run
-- allocates on, each the whole booked P&L of the slice, so each dimension's
-- sum is compared to the CTB total on its own, never both added together.
-- Closing-type periods are compared too (konsol#757 review M2). The year-end
-- close rows there carry the close's adjustment in the CTB's
-- retranslation_amount (konsolidat#259-1: the close moves amounts already
-- translated and creates no exchange difference), so the CTB's translated
-- amount is (local + the year's local so far) x rate - the year's translated
-- so far, not local x rate. The view applies the same formula to its own rows
-- of the key (close_adjustment), so the close row ties here and the year's
-- booked P&L through the Closing period nets to 0 in group currency
-- (assert_cost_allocation_group_pnl_year_end_close_nets_to_zero, the fixture
-- year_end_close). Nothing is excluded by period type any more.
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

-- the group's figure for the account: the CTB's group_amount plus the deal
-- journals' pro-rating lines of the period (UNION ALL + GROUP BY, never a
-- LEFT JOIN: join_use_nulls=0 would fill a missing side with 0 silently)
ctb_side as (
    select
        consolidation_group,
        data_area_id,
        fiscal_year,
        fiscal_period,
        main_account,
        sum(amount) as ctb_booked
    from (
        select
            c.consolidation_group as consolidation_group,
            c.data_area_id as data_area_id,
            toUInt16(c.fiscal_year) as fiscal_year,
            toUInt8(c.fiscal_period) as fiscal_period,
            c.main_account as main_account,
            c.group_amount as amount
        from {{ ref('gold_consolidated_trial_balance') }} as c

        union all

        select
            a.consolidation_group as consolidation_group,
            a.data_area_id as data_area_id,
            toUInt16(a.fiscal_year) as fiscal_year,
            toUInt8(a.fiscal_period) as fiscal_period,
            a.main_account as main_account,
            a.adjustment_amount as amount
        from {{ ref('gold_acquisition_adjustments') }} as a
        where a.adjustment_type = 'pnl_proration'

        union all

        select
            d.consolidation_group as consolidation_group,
            d.data_area_id as data_area_id,
            toUInt16(d.fiscal_year) as fiscal_year,
            toUInt8(d.fiscal_period) as fiscal_period,
            d.main_account as main_account,
            d.adjustment_amount as amount
        from {{ ref('gold_business_disposal_journal') }} as d
        where d.account_role = 'post_disposal_pnl'
    )
    group by consolidation_group, data_area_id, fiscal_year, fiscal_period, main_account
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
