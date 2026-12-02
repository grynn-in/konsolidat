{{
    config(
        materialized='table',
        engine='MergeTree()',
        order_by='(data_area_id, main_account, fiscal_year, fiscal_period)',
        schema='gold'
    )
}}

{# K.EPM-queryable shape of the GROUP-level consolidated trial balance, with
   balances (konsol#607; Deepak Pai, 27 Nov 2026; build choices recorded on
   konsol#607 under the standing rule).

   gold_fully_consolidated_tb carries entity rows and consolidation adjustment
   rows (CTA, IC eliminations, deal journals, topside, NCI) per
   consolidation_group. This model rolls them up to the group and puts the
   group in the entity slot the epm_batch query builder expects:

     data_area_id        the consolidation group (e.g. GROUP_CORP)
     main_account        the real GL account
     fiscal_year, fiscal_period
     consolidated_amount the period's MOVEMENT: every row of the group,
                         account and period summed (post-FX,
                         post-elimination, signed), as in the view this
                         model replaces
     period_end_amount   the BALANCE at period end. A balance-sheet account:
                         the running sum of consolidated_amount over
                         (fiscal_year, fiscal_period) from the account's first
                         movement, up to and including this row. A P&L account
                         (below): ytd_amount
     ytd_amount          the same running sum restarted each fiscal_year
                         (an Opening period 0 is part of its year)

   P&L balances (konsol#607 review fix, 2 Dec 2026, decided under the standing
   rule and recorded on konsol#607): a P&L account's period_end_amount IS its
   ytd_amount. P&L = silver_main_accounts.is_pnl = 1, or a code in
   journal_pnl_pseudo_accounts() (EQ_INCOME), as the journal close reads it. Why:
   silver_tb_movements synthesizes a year-end close only for 'Period-end
   balance' entity-years. On a 'Period movement' or 'Year-to-date movement' site
   nothing reverses a year's P&L in its Closing period unless the source ERP
   posts the close itself, so a running sum from inception would carry every
   past year's result in the P&L accounts. Where the close IS posted (synthesized
   or by the ERP), the year's P&L nets to 0 at the Closing period and the two
   readings agree. Retained earnings is a balance-sheet account and keeps the
   running sum, so on a site whose years are not closed it lacks those years'
   results: assert_consolidated_pnl_year_closed (warn) names each such
   (group, fiscal year).

   The decision (konsol#607): a balance is read from the warehouse, not summed
   by the reader. So the model is DENSE: a row for every period of the
   calendar, from the account's first movement period to the GROUP's last
   period that has any row, so that a period with no movement still reads its
   balance. A filler row carries consolidated_amount 0, so a sum of
   consolidated_amount over any range is what it was before. The calendar is
   epm_staging.fiscal_periods plus every (year, period) that has a movement,
   so a movement in an undeclared period (an Opening period 0, say) is never
   dropped. A period after the group's last period has no row, so its balance
   reads as nothing, not as the carried balance (konsol#632). No rounding.

   A TABLE rebuilt on every run, never incremental: a movement at P1 moves
   every later running sum. It replaced a VIEW of the same name;
   dbt-clickhouse 1.9.3's table materialization builds an intermediate table,
   renames the view to a backup and drops it, so an existing stack needs no
   manual DROP VIEW.

   join_use_nulls=0: the filler rows are added with UNION ALL + GROUP BY, never
   a LEFT JOIN + coalesce. Registered as Dataset `consolidated`, so
   =K.EPM("GROUP_CORP", 2024, 6, "510500", "consolidated_amount", "consolidated")
   reads the group figure live. #}

with movements as (
    select
        consolidation_group as data_area_id,
        fiscal_year,
        fiscal_period,
        main_account,
        sum(coalesce(amount, 0)) as consolidated_amount
    from {{ ref('gold_fully_consolidated_tb') }}
    group by
        consolidation_group,
        fiscal_year,
        fiscal_period,
        main_account
),

calendar as (
    select
        cal_year,
        cal_period,
        toUInt32(cal_year) * 1000 + cal_period as period_key
    from (
        select toUInt16(fiscal_year) as cal_year, toUInt8(fiscal_period) as cal_period
        from {{ source('epm_staging', 'fiscal_periods') }}
        union distinct
        select toUInt16(fiscal_year) as cal_year, toUInt8(fiscal_period) as cal_period
        from movements
    )
),

account_range as (
    select
        a.data_area_id as data_area_id,
        a.main_account as main_account,
        a.first_key as first_key,
        g.last_key as last_key
    from (
        select data_area_id, main_account, min(toUInt32(fiscal_year) * 1000 + fiscal_period) as first_key
        from movements
        group by data_area_id, main_account
    ) as a
    inner join (
        select data_area_id, max(toUInt32(fiscal_year) * 1000 + fiscal_period) as last_key
        from movements
        group by data_area_id
    ) as g
        on g.data_area_id = a.data_area_id
),

spine as (
    select
        r.data_area_id as data_area_id,
        c.cal_year as fiscal_year,
        c.cal_period as fiscal_period,
        r.main_account as main_account,
        toFloat64(0) as consolidated_amount
    from account_range as r
    cross join calendar as c
    where c.period_key >= r.first_key
      and c.period_key <= r.last_key
),

dense as (
    select
        data_area_id,
        fiscal_year,
        fiscal_period,
        main_account,
        sum(consolidated_amount) as consolidated_amount
    from (
        select
            data_area_id,
            toUInt16(fiscal_year) as fiscal_year,
            toUInt8(fiscal_period) as fiscal_period,
            main_account,
            consolidated_amount
        from movements
        union all
        select data_area_id, fiscal_year, fiscal_period, main_account, consolidated_amount
        from spine
    )
    group by data_area_id, fiscal_year, fiscal_period, main_account
),

{# konsol#607 review fix (2 Dec 2026): a P&L account's balance is its year to date.
   The chart's P&L accounts (silver_main_accounts.is_pnl = 1, the flag the journal
   close and silver_tb_movements read) and the P&L pseudo-accounts outside the
   chart (journal_pnl_pseudo_accounts(): EQ_INCOME). IN (subquery), never a LEFT
   JOIN: join_use_nulls=0. #}
pnl_accounts as (
    select main_account_id as main_account
    from {{ ref('silver_main_accounts') }}
    where is_pnl = 1
),

balances as (
    select
        data_area_id,
        fiscal_year,
        fiscal_period,
        main_account,
        consolidated_amount,
        sum(consolidated_amount) over (
            partition by data_area_id, main_account
            order by fiscal_year, fiscal_period
            rows between unbounded preceding and current row
        ) as running_amount,
        sum(consolidated_amount) over (
            partition by data_area_id, main_account, fiscal_year
            order by fiscal_year, fiscal_period
            rows between unbounded preceding and current row
        ) as ytd_amount
    from dense
)

select
    data_area_id,
    fiscal_year,
    fiscal_period,
    main_account,
    consolidated_amount,
    if(
        main_account in (select main_account from pnl_accounts)
            or main_account in ({{ "'" ~ journal_pnl_pseudo_accounts() | join("','") ~ "'" }}),
        ytd_amount,
        running_amount
    ) as period_end_amount,
    ytd_amount
from balances
