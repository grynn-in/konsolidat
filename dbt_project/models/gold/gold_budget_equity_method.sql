{{
    config(
        engine='MergeTree()',
        order_by='tuple()',
        pre_hook=[
            "{{ budget_rate_guard() }}"
        ]
    )
}}

{# konsol#660 B2, task T1: the BUDGET's equity method for every associate.

   Decided how: the HMD on konsol#660 (comment 7500860723) asked five questions, and this
   model builds option (a) for each, under the standing rule on 8 Dec 2026. These are NOT
   the product owner's picks; any other answer there changes this model.
     Q1 (a)  the associate's budgeted profit is the net P&L of its OWN budget rows (a P&L-only
             input is valid, through the 'unbalanced' layer); an associate with no rows posts
             nothing (a later WARN names it, task T6). Rejected: (b) a declared expected profit
             per associate, (c) zero, (d) the actuals run-rate.
     Q2 (a)  both lines at the Average rate of the Cycle's Rate Set, like the actuals: the
             investment is not retranslated at Closing and no associate CTA is posted
             (residual: share x profit x (Closing - Average)). Rejected: (b) Closing for
             EQ_INVEST with the difference to CTA, (c) Closing for both.
     Q3 (a)  no opening carrying amount: EQ_INVEST holds the Cycle year's share only; the stake a
             disposal keeps is B1's line 106. Rejected: (b) the actuals EQ_INVEST at as_of_date,
             (c) a declared opening.
     Q4 (a)  per layer of the associate's own rows (layers add up). Rejected: (b) one layer.
     Q5 (a)  no dividends, like the actuals (konsolidat#441, actuals and budget together).
             EQ_INVEST is overstated by the share of the year's dividends.

   What it posts. gold_equity_method_associates' journal (the actuals), read from the budget:
   for every row of gold_budget_entity_ownership at consolidation_method 'equity' with a
   complete chain, per (group, scenario, cycle, layer, associate, period),
     EQ_INCOME = effective_ownership_pct x net P&L of the associate's own rows x Average rate
     EQ_INVEST = -EQ_INCOME
   in the group's reporting currency. Signs as the actuals: net P&L is debit minus credit, so a
   profit is negative and its share a credit on EQ_INCOME and a debit on EQ_INVEST. The input
   rows are budget_equity_pnl() (macros/budget_rates.sql), which budget_rate_gaps() also reads,
   so the guard requires exactly the keys translated here.

   Rate. The Average rate in the Rate Set the row's Cycle declares (BUD-3; a CONSTANT set,
   konsol#592, holds one Average for the year, written per period), keyed on the period mapped
   through rate_period_map(); 1.0 when the associate's currency is the group's. Never the
   actuals set. A key with no usable Average rate stops the build BY NAME before the table is
   replaced: budget_rate_guard() is the pre_hook, and budget_rate_gaps() keys the associate's
   currency at the Average rate (task T2; assert_budget_translated_currency_has_a_governed_rate
   lists every key). The throwIf in `translated` is the second line of defence.

   Floor. A translated share of 0.01 or less in group currency posts no journal, the actuals'
   posting threshold (abs(equity_income_amount) > 0.01). It is not materiality_floor() (the
   half-cent below which an amount is zero): it is the rounding threshold below which a share is
   not a two-line entry, and the two models keep one threshold.

   Known limit (konsol#660 B2 review, finding 4; behaviour unchanged): the pick-up is not pro-rated
   for a period the associate holds only part of. A mid-period exit, or a mid-period step to
   equity (a Business Disposal that keeps a stake at 'equity'), takes the associate's whole-period
   P&L in every period gold_budget_entity_ownership holds it at 'equity', whatever the root's
   partial_period_treatment. The actuals cut a mid-period exit by that treatment
   (gold_ownership_exit_journal, line 105, the removed fraction); the budget does not yet.

   Read by gold_fully_consolidated_budget as its 'equity_method' layer (task T3); an exit whose
   method_before is 'equity' reverses the Cycle year's EQ_INVEST there, per layer (task T4).
   Nothing here reads or is read by the close.

   Pinned by assert_budget_equity_method_hand_table (fixture .held_from_start, hand case C). #}

-- depends_on: {{ source('epm_gold', 'currencies') }} {{ source('epm_staging', 'fiscal_periods') }} {{ source('epm_staging', 'budget_cycles') }}

with {{ budget_consolidation_inputs(with_periods=false) }},

equity_pnl as {{ budget_equity_pnl('budget_fact') }},

{# One Average rate per (set, from, to, year, period) in the Cycles' sets. anyIf over no rows is
   0, so presence is counted (n_average), never inferred from the value. #}
average_rates as (
    select
        rate_set as r_set,
        from_currency as r_from,
        to_currency as r_to,
        toUInt16(fiscal_year) as r_fy,
        toUInt16(fiscal_period) as r_fp,
        anyIf(toFloat64(rate), rate_type = 'Average') as gov_average,
        countIf(rate_type = 'Average') as n_average,
        countIf(rate_type = 'Average' and not (isFinite(rate) and rate > 0)) as n_invalid
    from {{ source('epm_staging', 'group_exchange_rates') }}
    where {{ budget_rate_set_predicate('rate_set') }}
    group by r_set, r_from, r_to, r_fy, r_fp
),

{# join_use_nulls=0: a rate miss fills n_average = 0, so the count is the signal. A missing,
   duplicated or invalid rate is NULL here and the throwIf refuses it, never a 0 or a 1.0. #}
translated as (
    select
        p.consolidation_group as consolidation_group,
        p.scenario_id as scenario_id,
        p.cycle as cycle,
        p.layer as layer,
        p.rate_set as rate_set,
        p.data_area_id as data_area_id,
        p.fiscal_year as fiscal_year,
        p.fiscal_period as fiscal_period,
        p.ownership_pct as ownership_pct,
        p.from_currency as accounting_currency,
        p.to_currency as reporting_currency,
        p.net_income as net_income,
        case
            when p.from_currency = p.to_currency then 1.0
            when gr.n_average != 1 or gr.n_invalid > 0 then null
            else gr.gov_average
        end as rate_or_null
    from equity_pnl as p
    left join average_rates as gr
        on gr.r_set = p.rate_set
        and gr.r_from = p.from_currency
        and gr.r_to = p.to_currency
        and gr.r_fy = p.rate_year
        and gr.r_fp = p.rate_period
    where throwIf(rate_or_null is null,
                  'konsol#660 B2: an associate''s currency has no usable Average rate into its group''s reporting currency in the Rate Set its budget Cycle declares (missing, duplicated, or zero, negative or not finite). budget_rate_guard should have refused first; assert_budget_translated_currency_has_a_governed_rate names every such key.') = 0
),

equity_income as (
    select
        consolidation_group, scenario_id, cycle, layer, rate_set, data_area_id, fiscal_year, fiscal_period,
        ownership_pct, accounting_currency, reporting_currency, net_income,
        assumeNotNull(rate_or_null) as average_rate,
        net_income * ownership_pct * assumeNotNull(rate_or_null) as equity_income_amount,
        concat('BEQ_', consolidation_group, '_', data_area_id, '_', cycle, '_', layer, '_',
               toString(fiscal_year), '_P', toString(fiscal_period)) as journal_id
    from translated
),

{# The posting threshold, as the actuals: a share of 0.01 or less is no journal. #}
posted as (
    select *
    from equity_income
    where abs(equity_income_amount) > 0.01
)

select
    consolidation_group, scenario_id, cycle, layer, data_area_id, fiscal_year, fiscal_period,
    'EQ_INCOME' as main_account,
    'Equity method - share of profit' as account_name,
    reporting_currency,
    equity_income_amount as amount,
    'equity_method' as adjustment_type,
    journal_id, rate_set, accounting_currency, net_income, ownership_pct, average_rate
from posted

union all

select
    consolidation_group, scenario_id, cycle, layer, data_area_id, fiscal_year, fiscal_period,
    'EQ_INVEST' as main_account,
    'Equity method - investment' as account_name,
    reporting_currency,
    -equity_income_amount as amount,
    'equity_method' as adjustment_type,
    journal_id, rate_set, accounting_currency, net_income, ownership_pct, average_rate
from posted
