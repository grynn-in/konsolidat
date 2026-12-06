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
-- Currency is the entity's declared functional currency (silver_entity_currencies,
-- the one answer for the books an entity keeps, konsol#110), stamped on every row
-- of the slice, the rows with no trial balance line included (a receiver on an
-- account it books nothing on, or a slice with no trial balance row at all: a run
-- frozen at approval whose period's trial balance has since gone). It is the
-- source the consolidation chain and gold_scenario_trial_balance's GL branch
-- read; the group view (konsol#269 option E) translates each entity's allocated
-- P&L from it. It is never taken from the trial balance rows (konsol#754: max()
-- over the slice gave '' to a slice with no rows, and that blank counted as a
-- second currency). LEFT JOIN: an entity with no declared currency keeps its rows
-- with currency '' (join_use_nulls=0 fills the default), and
-- assert_cost_allocation_pnl_currency_declared (error) names every such slice;
-- intake refuses an Entity without a Functional Currency (konsol#328), so live
-- this is a pin. That the trial balance IS in the entity's currency is the
-- intake rule (the TB declares its currency); on this side
-- assert_cost_allocation_pnl_tb_currency_is_entity_currency (error) names a
-- slice whose trial balance says otherwise, rather than this model picking one.
--
-- UNION ALL + GROUP BY for the amounts, not a LEFT JOIN: join_use_nulls=0 would
-- fill the side a key lacks with 0 silently, which is the right value here but
-- must be built openly. Decimal(38,16) throughout: booked is the trial balance's Decimal(38,4)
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
    -- the entity's declared currency; '' when the entity declares none
    -- (join_use_nulls=0), named by assert_cost_allocation_pnl_currency_declared
    ec.accounting_currency as currency,
    s.booked_total as booked,
    s.allocated_total as allocated,
    toDecimal128(s.booked_total + s.allocated_total, 16) as after,
    s.runs as runs
from summed as s
left join {{ ref('silver_entity_currencies') }} as ec
    on ec.data_area_id = s.data_area_id
