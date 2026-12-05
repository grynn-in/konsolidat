-- konsol#607 review fix (2 Dec 2026, decided under the standing rule, recorded on konsol#607). gold_consolidated_fact
-- reads a P&L account's period_end_amount as its ytd_amount, so the P&L restarts each fiscal year whatever the TB
-- basis. Retained earnings is a balance-sheet account and keeps its running sum from inception: it holds a year's
-- result only when something CLOSED the year into it. silver_tb_movements synthesizes that close (movement_kind
-- 'year_end_close') only for 'Period-end balance' entity-years. A member that files 'Period movement' or
-- 'Year-to-date movement' (or an undeclared basis, read as a movement) is closed only if the source ERP posts the
-- close itself, as activity: then its P&L nets to 0 over the year.
--
-- One row per (consolidation group, fiscal year) where
--   * the year is completed: a LATER fiscal year exists in the group's entity layer (journal_close_years(), the
--     rule the journal close and assert_journal_pnl_closed_at_year_end use), and
--   * some member entity's basis for the year (its last period's amount_basis in silver_tb_movements) is not
--     'Period-end balance', and
--   * that entity has no 'year_end_close' row for the year, and
--   * its P&L is still open: some P&L key (silver_main_accounts.is_pnl = 1; account x partner) sums over the year
--     to more than the entity's materiality floor in absolute value: half a minor unit of its accounting currency, read
--     from its consolidated TB rows (konsolidat#209 option B; the movements are local amounts). A year the ERP closed
--     nets to 0 and is not named.
-- The entities column lists the open members. Warn severity: the P&L accounts still read the right year to date;
-- what is wrong is the balance sheet, whose retained earnings lacks that year's result.
-- Fixture: test_fixtures/assert_consolidated_pnl_year_closed.must_flag.sql
{{ config(severity='warn') }}

with group_members as (
    select
        g.consolidation_group as consolidation_group,
        g.data_area_id as data_area_id,
        g.fiscal_year as fiscal_year,
        any(g.accounting_currency) as entity_currency,
        any(g.reporting_currency) as group_currency
    from {{ ref('gold_consolidated_trial_balance') }} as g
    inner join {{ journal_close_years() }} as y on y.consolidation_group = g.consolidation_group
    where g.fiscal_year < y.last_year
    group by g.consolidation_group, g.data_area_id, g.fiscal_year
),

entity_basis as (
    select
        data_area_id,
        fiscal_year,
        argMax(amount_basis, fiscal_period) as amount_basis
    from {{ ref('silver_tb_movements') }}
    where movement_kind != 'year_end_close'
    group by data_area_id, fiscal_year
),

{# every P&L key's total over the year; judged against the entity's floor in open_members #}
pnl_keys as (
    select
        data_area_id,
        fiscal_year,
        main_account,
        partner_data_area_id,
        sum(toFloat64(movement_amount)) as key_total
    from {{ ref('silver_tb_movements') }}
    where main_account in (select main_account_id from {{ ref('silver_main_accounts') }} where is_pnl = 1)
    group by data_area_id, fiscal_year, main_account, partner_data_area_id
),

open_members as (
    select
        m.consolidation_group as consolidation_group,
        m.fiscal_year as fiscal_year,
        m.data_area_id as data_area_id,
        any(b.amount_basis) as amount_basis
    from group_members as m
    inner join entity_basis as b
        on b.data_area_id = m.data_area_id
        and b.fiscal_year = m.fiscal_year
    inner join pnl_keys as p
        on p.data_area_id = m.data_area_id
        and p.fiscal_year = m.fiscal_year
    where b.amount_basis != 'Period-end balance'
      {# the entity's currency, else the group's reporting currency: a total key (join_use_nulls=0) #}
      and abs(p.key_total) > {{ currency_materiality_floor("if(m.entity_currency != '', m.entity_currency, m.group_currency)") }}
      and (m.data_area_id, m.fiscal_year) not in (
          select data_area_id, fiscal_year
          from {{ ref('silver_tb_movements') }}
          where movement_kind = 'year_end_close'
      )
    group by m.consolidation_group, m.fiscal_year, m.data_area_id
)

select
    consolidation_group,
    fiscal_year,
    arrayStringConcat(arraySort(groupUniqArray(concat(data_area_id, ' (', if(amount_basis = '', 'undeclared basis', amount_basis), ')'))), ', ') as entities,
    concat(
        'FY', toString(fiscal_year), ' of ', consolidation_group,
        ' is not closed: its retained earnings lack that year''s result unless the source ERP closes it',
        ' (no year-end close for ', toString(uniqExact(data_area_id)), ' movement-basis member(s) with open P&L)'
    ) as message
from open_members
group by consolidation_group, fiscal_year
