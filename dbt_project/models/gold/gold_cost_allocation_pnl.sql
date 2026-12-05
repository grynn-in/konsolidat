{{
    config(
        engine='MergeTree()',
        order_by='(scenario_id, data_area_id, fiscal_year, fiscal_period, allocation_dimension, member, main_account)'
    )
}}

-- The allocated P&L by department (konsol#269 option E, stage B; Deepak Pai,
-- 2 Dec 2026). One row per (scenario, entity, year, period, allocation dimension,
-- member, account): what the scenario trial balance books on the member and
-- account (`booked`), what the approved allocation runs move onto or off it
-- (`allocated`, the sum of their lines) and the result (`after` = booked +
-- allocated). The Desk report "Allocated P&L" and the Excel measure read it; the
-- Total row of the report, Σ after = Σ booked per slice, is asserted by
-- assert_cost_allocation_pnl_conserved, and the line coverage per key by
-- assert_cost_allocation_pnl_matches_lines.
--
-- Scope (amended 5 Dec 2026, review of konsolidat#410). Every (scenario, entity,
-- year, dimension) that has at least one line in gold_cost_allocation (live and
-- frozen, every approved run) in ANY period of the year, crossed with every
-- period the scenario trial balance holds for that (scenario, entity, year); plus
-- the slice of any line whose period has no trial balance row, so no line is ever
-- dropped. A period with no run shows booked = the trial balance, allocated 0,
-- runs [] and after = booked, so the report's Year to Date sum (periods 1..P)
-- never leaves out a period's booked P&L (assert_cost_allocation_pnl_year_to_date:
-- runs in P1 and P3, none in P2). A year no run allocates has no rows, and the
-- report says so rather than showing booked amounts as if they were allocated.
-- Within a slice the
-- accounts are every P&L account of the chart (silver_main_accounts.is_pnl, the
-- same flag gold_trial_balance carries) that the scenario trial balance holds
-- for the slice, plus any account the lines touch even if it is not P&L (an
-- allocation account declared outside the P&L, say), so no line is dropped and
-- conservation can hold. A balance-sheet account no line touches is left out.
--
-- Member. The trial balance is projected onto the run's dimension by
-- cost_allocation_member_expr, the multiIf over the site's budget dimensions
-- that the lines themselves were computed with, so no dimension name is written
-- here; a row with no member on that dimension has member '' (the report shows
-- it as Unassigned, konsol#111), and so does a slice whose dimension is not a
-- budget dimension (assert_cost_allocation_dimension_declared names the run).
--
-- Booked is today's trial balance, for a Freeze at Approval run too (declared,
-- as stage A's Booked column): a frozen run whose sender has since moved shows
-- after != 0 at the sender, and assert_cost_allocation_frozen_drift names it.
--
-- Currency is the scenario trial balance's for the slice's entity, stamped on
-- every row of the slice, the rows with no trial balance line included (a
-- receiver on an account it books nothing on). The warehouse keeps one currency
-- per entity (assert_scenario_tb_currency_declared, assert_budget_currency_is_
-- entity_currency); max() over the slice picks that one, and '' is what a slice
-- with no trial balance rows gets.
--
-- UNION ALL + GROUP BY, not a LEFT JOIN: join_use_nulls=0 would fill the side a
-- key lacks with 0 silently, which is the right value here but must be built
-- openly. Decimal(38,16) throughout: booked is the trial balance's Decimal(38,4)
-- rescaled, allocated the lines' Decimal(38,16), so after is exact.
with lines as (
    select
        scenario_id, data_area_id, fiscal_year, fiscal_period, allocation_dimension,
        member, main_account, run, amount
    from {{ ref('gold_cost_allocation') }}
),

-- The years (and dimensions) the runs allocate in ...
allocated_years as (
    select distinct scenario_id, data_area_id, fiscal_year, allocation_dimension
    from lines
),

-- ... crossed with every period the trial balance holds for them, plus the
-- period of every line (a line whose period has no trial balance row is kept).
-- UNION ALL + DISTINCT, so the inner join below adds nothing a line lacks.
slices as (
    select distinct scenario_id, data_area_id, fiscal_year, fiscal_period, allocation_dimension
    from (
        select
            y.scenario_id as scenario_id,
            y.data_area_id as data_area_id,
            y.fiscal_year as fiscal_year,
            p.fiscal_period as fiscal_period,
            y.allocation_dimension as allocation_dimension
        from allocated_years as y
        inner join (
            select distinct scenario_id, data_area_id, fiscal_year, fiscal_period
            from {{ ref('gold_scenario_trial_balance') }}
            where (scenario_id, data_area_id, fiscal_year)
                  in (select scenario_id, data_area_id, fiscal_year from allocated_years)
        ) as p
            on p.scenario_id = y.scenario_id
            and p.data_area_id = y.data_area_id
            and p.fiscal_year = y.fiscal_year

        union all

        select scenario_id, data_area_id, fiscal_year, fiscal_period, allocation_dimension
        from lines
    )
),

line_accounts as (
    select distinct scenario_id, data_area_id, fiscal_year, fiscal_period, allocation_dimension, main_account
    from lines
),

pnl_accounts as (
    select main_account_id
    from {{ ref('silver_main_accounts') }}
    where is_pnl = 1
),

-- The trial balance of each slice, projected onto its dimension: the P&L
-- accounts, plus the accounts the lines touch.
booked as (
    select
        r.scenario_id as scenario_id,
        r.data_area_id as data_area_id,
        r.fiscal_year as fiscal_year,
        r.fiscal_period as fiscal_period,
        r.allocation_dimension as allocation_dimension,
        {{ cost_allocation_member_expr('tb') }} as member,
        tb.main_account as main_account,
        tb.currency as currency,
        toDecimal128(tb.amount, 16) as booked
    from slices as r
    inner join {{ ref('gold_scenario_trial_balance') }} as tb
        on tb.scenario_id = r.scenario_id
        and tb.data_area_id = r.data_area_id
        and tb.fiscal_year = r.fiscal_year
        and tb.fiscal_period = r.fiscal_period
    where tb.main_account in (select main_account_id from pnl_accounts)
       or (r.scenario_id, r.data_area_id, r.fiscal_year, r.fiscal_period, r.allocation_dimension, tb.main_account)
          in (select scenario_id, data_area_id, fiscal_year, fiscal_period, allocation_dimension, main_account
              from line_accounts)
),

-- One currency per slice: the trial balance's; '' for a slice with no trial
-- balance row (the UNION keeps every slice, so the join below is lossless).
slice_currency as (
    select scenario_id, data_area_id, fiscal_year, fiscal_period, max(currency) as currency
    from (
        select scenario_id, data_area_id, fiscal_year, fiscal_period, '' as currency from slices
        union all
        select scenario_id, data_area_id, fiscal_year, fiscal_period, currency from booked
    )
    group by scenario_id, data_area_id, fiscal_year, fiscal_period
),

parts as (
    select
        scenario_id, data_area_id, fiscal_year, fiscal_period, allocation_dimension, member, main_account,
        booked, toDecimal128(0, 16) as allocated, '' as run
    from booked

    union all

    select
        scenario_id, data_area_id, fiscal_year, fiscal_period, allocation_dimension, member, main_account,
        toDecimal128(0, 16) as booked, amount as allocated, run
    from lines
),

summed as (
    select
        scenario_id, data_area_id, fiscal_year, fiscal_period, allocation_dimension, member, main_account,
        toDecimal128(sum(booked), 16) as booked_total,
        toDecimal128(sum(allocated), 16) as allocated_total,
        arraySort(groupUniqArrayIf(run, run != '')) as runs
    from parts
    group by scenario_id, data_area_id, fiscal_year, fiscal_period, allocation_dimension, member, main_account
)

select
    s.scenario_id as scenario_id,
    s.data_area_id as data_area_id,
    -- pinned to the contract: the slices UNION the trial balance's periods with
    -- the lines', and ClickHouse widens a union to the common supertype
    toUInt16(s.fiscal_year) as fiscal_year,
    toUInt8(s.fiscal_period) as fiscal_period,
    s.allocation_dimension as allocation_dimension,
    s.member as member,
    s.main_account as main_account,
    c.currency as currency,
    s.booked_total as booked,
    s.allocated_total as allocated,
    toDecimal128(s.booked_total + s.allocated_total, 16) as after,
    s.runs as runs
from summed as s
inner join slice_currency as c
    on c.scenario_id = s.scenario_id
    and c.data_area_id = s.data_area_id
    and c.fiscal_year = s.fiscal_year
    and c.fiscal_period = s.fiscal_period
