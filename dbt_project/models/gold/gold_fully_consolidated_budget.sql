{{
    config(
        materialized='table',
        engine='MergeTree()',
        order_by='tuple()'
    )
}}

{# konsol#348 S4 (W6; S4-Q3 a, S4-Q4 a, S4-Q8 b): the fully consolidated BUDGET, in the shape of
   gold_fully_consolidated_tb plus three grain columns (scenario_id, cycle, layer), over
   gold_consolidated_budget_tb. S5's readers read the same columns for a budget as for the
   actuals: (consolidation_group, data_area_id, fiscal_year, fiscal_period, main_account,
   account_name, the budget dimensions, scenario_id, cycle, layer, reporting_currency, amount,
   adjustment_type, journal_id). The grain columns sit after the dimensions, where the core
   placed them in gold_consolidated_budget_tb. The dimensions are the budget dimensions
   (get_budget_dimensions(), the chart's in_budget subset, BUD-8-2), as in that model.

   Six layers, each a consolidation of its own per (scenario, cycle, layer): a layer's plug is
   never computed across another layer, Cycle or scenario (that would telescope two
   consolidations into one; assert_budget_consolidated_balances catches it). For each (group,
   scenario, cycle, layer, entity, period) let
       L = sum of local_amount (the budget in the entity's currency),
       G = sum of group_amount (translated, at the operator's share for a joint operation),
       C = the period's Closing rate, entity currency -> group currency, in the Cycle's Rate Set
           (the row's closing_rate: the core resolved it from the governed rates keyed by
           rate_set and the mapped rate period; 1.0 for a same-currency entity),
       s = the share group_amount carries: ownership_pct for 'proportional', 1 otherwise.

   - 'entity'           sum(group_amount) per account and dimensions, as gold_fully_consolidated_tb's
                        layer 1. A budget has one row per key already (partner_data_area_id is ''
                        on every row), so the sum is over nothing but the key itself.
   - 'unbalanced'       -L x C x s (S4-Q8 b): the budget's OWN local imbalance, translated at the
                        closing rate. The actuals are double-entry (L = 0, a trial balance), but a
                        budget need not be: every Budget Annual Input is one line, so a P&L-only
                        budget (revenue and costs, nothing on the balance sheet) does not sum to
                        zero in its own currency. That gap is not a currency effect and is
                        reported as its own layer, on the literal main_account 'UNBALANCED',
                        dimensions blank, one row per consolidation (0 for a double-entry budget).
   - 'cta'              -(G - L x C x s): the TRANSLATION DIFFERENCE only, what the residual of a
                        double-entry budget would be. For L = 0 this is gold_fx_revaluation's whole
                        residual -sum(group_amount), unchanged; for L != 0 the local gap, which the
                        whole residual would have called CTA, is in 'unbalanced' instead. One plug
                        row per (group, entity, period) and here per (scenario, cycle, layer),
                        main_account the literal 'CTA', dimensions blank. A same-currency entity's
                        difference is 0 and the row is still emitted, as for the actuals.
   - 'nci_attribution'  gold_nci_attribution_journal's formula: for a full-method subsidiary owned
                        below 100%, result_share = sum(nci_amount) over the period's P&L rows and
                        cta_share = (1 - ownership) x the entity's CTA plug (the translation
                        difference above); lines retained-earnings -result_share, 'CTA' -cta_share,
                        the group's nci_account result_share + cta_share; a zero line is omitted, a
                        journal whose two shares are both 0 is omitted; no retained-earnings account
                        in the chart or no nci_account on the group's root means no journal (inner
                        joins, as there). What differs from the actuals' journal: ownership_pct and
                        consolidation_method are read from the budget rows themselves (the core
                        carries them from the budget's own ownership resolution, and already keeps
                        only has_complete_chain = 1 rows), not from gold_entity_ownership, whose
                        spine is the actuals' periods; and the year-end close exclusion is moot
                        (a budget posts no close rows, is_year_end_close is 0 throughout). The
                        minority takes no share of 'unbalanced': it is neither a result nor OCI.
                        journal_id is 'NCI-{group}-{entity}-{FY}-P{period}-{scenario}-{cycle}-{layer}'.
    - 'ownership_exit'  konsol#552 step 1 (decided 18 Nov 2026 by Deepak Pai: option C, a declared
                        budget_exit_treatment on the group root; this layer is its 'Follow ownership' value).
                        Under 'Follow ownership' only, the budget twin of gold_ownership_exit_journal: for each
                        exit event (G, E, P) of gold_budget_ownership_exits whose method before is 'full' or
                        'proportional', and each (scenario, cycle, layer) whose Cycle's fiscal year is P's year,
                        a journal in P that reverses the cumulative amount through P of E's non-equity balance
                        sheet (line 0), 'UNBALANCED' (Q4 a), 'CTA' (the cta layer plus the nci_attribution CTA
                        leg, line 103) and the root's nci_account (line 104), takes the P&L after the exit date
                        out of P by the root's partial_period_treatment (line 105, Q3 a, as line 105 of
                        gold_business_disposal_journal), and is balanced on line 199: the root's
                        exit_gain_loss_account for a 'bare' exit, its disposal_gain_loss_account for a
                        'disposal' exit (Q2 b: the budget has no disposal journal, so a full Business Disposal's
                        link end derecognises here, against the account the actuals book it to). A blank
                        balancing account posts nothing for that event. journal_id is
                        'EXIT_{group}_{entity}_{FY}_P{period}_{scenario}_{cycle}_{layer}'. Dimensions blank
                        (deal-journal rule), except line 105, which keeps the slice it is taken from (as the
                        disposal journal's line 105, konsolidat#245 Q2 A). Q2, Q3 and Q4 were taken under the
                        standing rule, 5 Dec 2026 (konsol#552 comment).

   - 'equity_method'    konsol#660 B2, task T3 (HMD konsol#660 comment 7500860723, option (a) for Q1-Q5, taken under
                        the standing rule on 8 Dec 2026, NOT the product owner's pick). gold_budget_equity_method's
                        journal, as read: for every associate held at 'equity' with a complete chain, per (group,
                        scenario, cycle, layer, associate, period), EQ_INCOME = effective ownership x the net P&L of the
                        associate's own rows x the Average rate of the Cycle's Rate Set, and EQ_INVEST its negation.
                        EQ_INCOME and EQ_INVEST are the actuals' pseudo-accounts, outside the chart (silver_main_accounts
                        has neither), as gold_fully_consolidated_tb carries them. Dimensions blank (deal-journal rule);
                        journal_id 'BEQ_{group}_{entity}_{cycle}_{layer}_{FY}_P{period}'. The associate is not in
                        gold_consolidated_budget_tb (the core keeps 'full' and 'proportional' only), so it has no
                        entity, unbalanced or cta row: the two lines are all this model holds for it, and they net to 0.

   G + (-L x C x s) + (-(G - L x C x s)) = 0, and the attribution, exit and equity-method journals each net to 0, so
   within one (group, scenario, cycle, layer, entity, period) the layers sum to 0 by construction
   (assert_budget_consolidated_balances, error); assert_budget_consolidated_plugs_hand_table pins
   the two plugs as literals on a double-entry and on a P&L-only fixture.

   C is never 0 or 1 by default. The core's throwIf refuses a row whose Cycle's set has no usable
   Closing and Average rate (translation_rate null), and budget_rate_guard refuses the build by
   name before that; if a row still reached here with a closing_rate that is not a positive
   finite number, `refusal` stops this build naming the consolidation.

   Absent, by decision:
   - 'ic_elimination' (konsol#427): a budget has no partner, so no intercompany pair exists to
     eliminate. This model is the budget BEFORE ELIMINATIONS, and every reader labels it so.
   - deal journals ('acquisition', 'goodwill_amortisation', 'disposal', 'pnl_proration') and
     'topside' (konsol#425): actuals-only journals with no scenario key. The exceptions are the ownership
     exit, present under 'Follow ownership' (konsol#552, above), and 'equity_method' (konsol#660 B2, above).

   A table, rebuilt whole with gold_consolidated_budget_tb (S4-Q4 a): no orchestrator scope. Nothing
   here reads or is read by the close (gold_fully_consolidated_tb, the close fingerprint;
   tests/test_budget_outside_close.py pins it). #}

{# Layer 1: entity translated balances, at the account and dimension grain. #}
with entity_balances as (
    select
        consolidation_group,
        data_area_id,
        fiscal_year,
        fiscal_period,
        main_account,
        account_name,
        {{ dim_select(dims=get_budget_dimensions(), trailing=true) }}
        scenario_id,
        cycle,
        layer,
        reporting_currency,
        sum(group_amount) as amount,
        'entity' as adjustment_type,
        '' as journal_id
    from {{ ref('gold_consolidated_budget_tb') }}
    group by
        consolidation_group,
        data_area_id,
        fiscal_year,
        fiscal_period,
        main_account,
        account_name,
        {{ dim_group_by(dims=get_budget_dimensions(), trailing=true) }}
        scenario_id,
        cycle,
        layer,
        reporting_currency
),

{# The entity's sums per consolidation (gold_fx_revaluation's entity_residual, keyed on scenario,
   cycle and layer as well), with the ownership and the closing rate the core resolved for the
   period: one value each per (group, entity, period, set), so any() reads them. Aliases differ
   from the column names a sibling aggregate reads (CYCLIC_ALIASES). #}
entity_sums as (
    select
        consolidation_group,
        data_area_id,
        fiscal_year,
        fiscal_period,
        scenario_id,
        cycle,
        layer,
        any(reporting_currency) as group_currency,
        any(accounting_currency) as entity_currency,
        any(ownership_pct) as pct,
        any(consolidation_method) as method,
        any(closing_rate) as c_rate,
        toFloat64(sum(local_amount)) as local_sum,
        toFloat64(sum(group_amount)) as group_sum
    from {{ ref('gold_consolidated_budget_tb') }}
    group by
        consolidation_group,
        data_area_id,
        fiscal_year,
        fiscal_period,
        scenario_id,
        cycle,
        layer
),

{# S4-Q8 (b): L x C x s, then the two plugs. #}
entity_residual as (
    select
        consolidation_group,
        data_area_id,
        fiscal_year,
        fiscal_period,
        scenario_id,
        cycle,
        layer,
        group_currency as reporting_currency,
        entity_currency,
        pct as ownership_pct,
        method as consolidation_method,
        c_rate as closing_rate,
        -(local_sum * c_rate * if(method = 'proportional', pct, 1.0)) as unbalanced_amount,
        -(group_sum - local_sum * c_rate * if(method = 'proportional', pct, 1.0)) as cta_amount
    from entity_sums
),

{# A consolidation whose closing rate is not a positive finite number. The core and the pre_hook
   guard refuse such a build earlier; this names the key if one gets through, and never plugs at
   0 or 1. The outer WHERE keeps the row only when there is something to refuse, so the CAST (which
   raises with its message) is never evaluated on a clean run. #}
refusal as (
    select cast(
        concat(
            'konsol#348 S4-Q8 refused before the fully consolidated budget was replaced: ', toString(n),
            ' consolidation(s) with no usable Closing rate for the unbalanced / CTA split (closing_rate must be a positive finite number in the Cycle''s Rate Set): ',
            keys, '. No fallback: no plug is translated at 0 or 1.0.'
        ) as UInt8) as refused
    from (
        select
            count() as n,
            arrayStringConcat(arraySlice(arraySort(groupArray(
                concat(consolidation_group, ' ', data_area_id, ' ', scenario_id, ' ', cycle, ' ', layer,
                       ' FY', toString(fiscal_year), ' P', toString(fiscal_period), ' ',
                       entity_currency, '->', reporting_currency, ' closing_rate ', toString(closing_rate)))), 1, 50), '; ') as keys
        from entity_residual
        where not (closing_rate > 0 and isFinite(closing_rate))
    )
    where n > 0
),

{# Layer 2 (budget only): the budget's own local imbalance at the closing rate. #}
unbalanced_entries as (
    select
        consolidation_group,
        data_area_id,
        fiscal_year,
        fiscal_period,
        'UNBALANCED' as main_account,
        'Unbalanced budget' as account_name,
        {{ dim_empty_strings(dims=get_budget_dimensions(), trailing=true) }}
        scenario_id,
        cycle,
        layer,
        reporting_currency,
        unbalanced_amount as amount,
        'unbalanced' as adjustment_type,
        '' as journal_id
    from entity_residual
),

{# Layer 3: CTA plug rows, the translation difference only. #}
cta_entries as (
    select
        consolidation_group,
        data_area_id,
        fiscal_year,
        fiscal_period,
        'CTA' as main_account,
        'CTA' as account_name,
        {{ dim_empty_strings(dims=get_budget_dimensions(), trailing=true) }}
        scenario_id,
        cycle,
        layer,
        reporting_currency,
        cta_amount as amount,
        'cta' as adjustment_type,
        '' as journal_id
    from entity_residual
),

{# Layer 7: NCI attribution. The minority's share of the period's P&L, per consolidation. #}
result as (
    select
        consolidation_group,
        data_area_id,
        fiscal_year,
        fiscal_period,
        scenario_id,
        cycle,
        layer,
        sum(toFloat64(nci_amount)) as result_share
    from {{ ref('gold_consolidated_budget_tb') }}
    where is_pnl = 1
    group by
        consolidation_group,
        data_area_id,
        fiscal_year,
        fiscal_period,
        scenario_id,
        cycle,
        layer
),

{# Scope as gold_nci_attribution_journal's: full method, below 100%. has_complete_chain = 1 is
   already the core's filter. An unmatched LEFT JOIN fills 0 under join_use_nulls = 0: no P&L row
   reads as a zero result share, which is what is meant. #}
shares as (
    select
        er.consolidation_group as consolidation_group,
        er.data_area_id as data_area_id,
        er.fiscal_year as fiscal_year,
        er.fiscal_period as fiscal_period,
        er.scenario_id as scenario_id,
        er.cycle as cycle,
        er.layer as layer,
        er.reporting_currency as reporting_currency,
        r.result_share as result_share,
        (1.0 - er.ownership_pct) * er.cta_amount as cta_share
    from entity_residual as er
    left join result as r
        on r.consolidation_group = er.consolidation_group
        and r.data_area_id = er.data_area_id
        and r.fiscal_year = er.fiscal_year
        and r.fiscal_period = er.fiscal_period
        and r.scenario_id = er.scenario_id
        and r.cycle = er.cycle
        and r.layer = er.layer
    where er.consolidation_method = 'full'
      and er.ownership_pct < 1 - 0.000001
      and (abs(r.result_share) > 0.000001
           or abs((1.0 - er.ownership_pct) * er.cta_amount) > 0.000001)
),

group_nci as (
    {{ ic_group_nci_accounts() }}
),

re_account as (
    select
        min(main_account_id) as re_account,
        argMin(account_name, main_account_id) as re_name
    from {{ ref('silver_main_accounts') }}
    where is_retained_earnings = 1
),

nci_names as (
    select main_account_id, any(account_name) as account_name
    from {{ ref('silver_main_accounts') }}
    group by main_account_id
),

journal as (
    select
        sh.consolidation_group as consolidation_group,
        sh.data_area_id as data_area_id,
        sh.fiscal_year as fiscal_year,
        sh.fiscal_period as fiscal_period,
        sh.scenario_id as scenario_id,
        sh.cycle as cycle,
        sh.layer as layer,
        sh.reporting_currency as reporting_currency,
        sh.result_share as result_share,
        sh.cta_share as cta_share,
        gn.declared_nci_account as nci_account,
        if(nn.account_name = '', gn.declared_nci_account, nn.account_name) as nci_name,
        re.re_account as re_account,
        re.re_name as re_name,
        concat('NCI-', sh.consolidation_group, '-', sh.data_area_id, '-',
               toString(sh.fiscal_year), '-P', toString(sh.fiscal_period), '-',
               sh.scenario_id, '-', sh.cycle, '-', sh.layer) as journal_id
    from shares as sh
    inner join group_nci as gn
        on gn.nci_group = sh.consolidation_group
        and gn.declared_nci_account != ''
    cross join re_account as re
    left join nci_names as nn
        on nn.main_account_id = gn.declared_nci_account
    where re.re_account != ''
),

nci_attribution as (
    select
        consolidation_group,
        data_area_id,
        fiscal_year,
        fiscal_period,
        re_account as main_account,
        re_name as account_name,
        {{ dim_empty_strings(dims=get_budget_dimensions(), trailing=true) }}
        scenario_id,
        cycle,
        layer,
        reporting_currency,
        -result_share as amount,
        'nci_attribution' as adjustment_type,
        journal_id
    from journal
    where abs(result_share) > 0.000001

    union all

    select
        consolidation_group,
        data_area_id,
        fiscal_year,
        fiscal_period,
        'CTA' as main_account,
        'CTA' as account_name,
        {{ dim_empty_strings(dims=get_budget_dimensions(), trailing=true) }}
        scenario_id,
        cycle,
        layer,
        reporting_currency,
        -cta_share as amount,
        'nci_attribution' as adjustment_type,
        journal_id
    from journal
    where abs(cta_share) > 0.000001

    union all

    select
        consolidation_group,
        data_area_id,
        fiscal_year,
        fiscal_period,
        nci_account as main_account,
        nci_name as account_name,
        {{ dim_empty_strings(dims=get_budget_dimensions(), trailing=true) }}
        scenario_id,
        cycle,
        layer,
        reporting_currency,
        result_share + cta_share as amount,
        'nci_attribution' as adjustment_type,
        journal_id
    from journal
    where abs(result_share + cta_share) > 0.000001
),

{# Layer 'ownership_exit' (konsol#552 step 1; decided 18 Nov 2026 by Deepak Pai, option C, value
   'Follow ownership'; Q2 b and Q4 a taken under the standing rule, 5 Dec 2026). The budget twin of
   gold_ownership_exit_journal: one journal per exit event (G, E, P) of gold_budget_ownership_exits and per
   consolidation (scenario, cycle, layer) whose Cycle's fiscal year is P's year. Posted in P, in group currency,
   dimensions blank (the deal-journal rule, 3 Oct 2026). It reverses what this model carried for E through AND
   including P, read from the layers above, and is balanced by construction:
     (0)   every non-equity balance-sheet account of E (gold_consolidated_budget_tb's group_amount, the
           'entity' layer summed over the dimensions; equity is silver_main_accounts.is_equity, as the actuals)
     (-)   'UNBALANCED', the 'unbalanced' layer (Q4 a: everything carried for E is derecognised)
     (103) 'CTA', the 'cta' layer plus the nci_attribution CTA leg
     (104) the root's nci_account, the nci_attribution NCI line (its retained-earnings leg stays, IFRS 10.B98)
     (105) Q3 a: the exit period's P&L after the exit date, by the root's partial_period_treatment, as line 105
           of gold_business_disposal_journal (post_disposal_pnl_lines). Under 'Pro-rate by days' with the
           cut_date before P's last day: for every P&L account AND dimension slice of E in P (the entity layer),
           -(group_amount x f), f = partial_period_removed_fraction('disposal', cut_date, P start, P end), so the
           exit day stays with the group. 'Whole period', 'Stub trial balance' (the budget has no stub, so a stub
           is the whole period, by decision), an undeclared treatment and an exit on P's last day post no line
           105, as there. An undeclared treatment on a mid-period exit is refused by assert_budget_exit_treatment_declared
           (ERROR), so the build stops before a budget reads without line 105. Materiality floor per slice, as there.
           P's span is the declared Regular period of epm_staging.fiscal_periods.
     (106) konsol#660 B1, task T3 (standing rule, not the product owner's pick: Q1 a, Q3 a; Q2 b, no proceeds line).
           A 'disposal' exit whose Business Disposal kept a stake (retained_interest_pct > 0, method 'equity' and
           'none' alike, as line 106 of gold_business_disposal_journal): Dr the root's retained_interest_account by
           retained_interest_fair_value translated at the Cycle's Rate Set Closing rate for P (budget_retained_stakes(),
           macros/budget_rates.sql: the rate the budget translates its balance sheet at, BUD-3 / konsol#592, never the
           actuals set). A blank retained_interest_account or a stake currency with no usable rate in the Cycle's
           set posts NOTHING for that event in that Cycle's consolidations (no line 0, 105, 106 or 199), never a
           journal without the stake and never a fallback rate; assert_budget_exit_treatment_declared (ERROR) names it.
           Once per (scenario, cycle), in ONE layer (konsol#660 B1 review, findings 1 and 2; standing rule, 7 Dec 2026,
           not the product owner's pick). Layers are additive (gold_spread_budget: the final budget is the sum of all
           layers), so a stake booked in every layer would count once per layer. The stake layer is 'base' when E has
           carried rows in it for that consolidation; otherwise the first of 'challenge', 'management', 'board' it has
           rows in, then any other layer by name; and 'base' when E has no budget rows in the Cycle at all. The
           consolidations are every approved Cycle of P's fiscal year (staging budget_cycles holds docstatus 1 only,
           via budget_retained_stakes()), so a disposed entity with no budget rows still books its stake. Each layer's
           line 199 balances that layer's own lines 0, 105 and 106, so the sum over layers is the whole exit.
     (199) the balance, minus the sum of every line above (105 and 106 included): exit_gain_loss_account for a 'bare' exit, disposal_gain_loss_account for a 'disposal'
           exit (Q2 b, as the actuals book a full Business Disposal). Blank account: nothing is posted for the
           event, and a separate ERROR test names it.
   A later exit of the stake (konsol#660 B1, task T5; standing rule, not the product owner's pick): an exit of E with
   method_before 'equity' whose window the stake's 'disposal' exit bounds (that exit is the latest earlier event of
   (G, E)) and whose Business Disposal kept the stake at 'equity' reverses its line 106 in the same consolidations and layer:
   Cr retained_interest_account by the amount booked, Dr line 199 (the account of its own exit kind: exit_gain_loss_account
   for a 'bare' exit). As the actuals' line 105 (gold_ownership_exit_journal, konsolidat#310 K2.4b). Only in a
   consolidation whose Cycle booked the stake, so a
   later exit in another fiscal year (another Cycle, which never carried it) posts nothing. A stake kept at 'none' is
   a financial asset: its successor is not live, no exit is raised, and the stake stays.
   Lower bound, as the actuals: after an earlier in-scope exit of (G, E) the next one reverses only from the
   period after it (that journal derecognised everything up to and including its period).
   EQ_INVEST at an 'equity' exit (konsol#660 B2, task T4; HMD konsol#660 comment 7500860723, standing rule, 8 Dec 2026,
   NOT the product owner's pick): every exit of (G, E) under 'Follow ownership' whose method_before is 'equity', a later
   exit of a kept stake or an associate held at equity from the start alike, also reverses the EQ_INVEST the
   'equity_method' layer carried for E, as the actuals' line 105 does (gold_ownership_exit_journal, task X5): per
   consolidation whose Cycle's fiscal year is P's year, the sum of E's EQ_INVEST through AND including P, from the
   period after the latest earlier exit of (G, E) (the same lower bound), posted negated on EQ_INVEST. EQ_INVEST exists
   per layer (gold_budget_equity_method, Q4 a), so each layer reverses its own EQ_INVEST in that layer, and that layer's
   line 199 balances it; the stake's reversal (line 106) stays in the one stake layer. EQ_INCOME stays (the share of past
   results is in group reserves), as there. A blank balancing account posts nothing; a 'disposal' exit blocked for that
   Cycle (budget_blocked_exits) posts nothing, as its other lines. #}
budget_exit_policy as (
    select
        consolidation_group,
        any(budget_exit_treatment) as exit_treatment,
        any(exit_gain_loss_account) as exit_account,
        any(disposal_gain_loss_account) as disposal_account,
        any(partial_period_treatment) as period_treatment
    from {{ source('epm_gold', 'consolidation_groups') }}
    where data_area_id = ''
    group by consolidation_group
),

budget_exit_events as (
    select
        x.consolidation_group as consolidation_group,
        x.data_area_id as data_area_id,
        x.fiscal_year as fiscal_year,
        x.fiscal_period as fiscal_period,
        toUInt16(x.fiscal_year) as exit_year,
        toUInt16(x.fiscal_period) as exit_period,
        if(x.exit_kind = 'disposal', bp.disposal_account, bp.exit_account) as balancing_account,
        x.exit_kind as exit_kind,
        x.cut_date as cut_date,
        bp.period_treatment as period_treatment
    from {{ ref('gold_budget_ownership_exits') }} as x
    inner join budget_exit_policy as bp
        on bp.consolidation_group = x.consolidation_group
    where bp.exit_treatment = 'Follow ownership'
      and x.method_before in ('full', 'proportional')
),

{# 0 = no earlier exit of (G, E): all history #}
budget_exit_bounds as (
    select
        e.*,
        lagInFrame(toUInt32(e.exit_year) * 1000 + e.exit_period, 1, toUInt32(0)) over (
            partition by e.consolidation_group, e.data_area_id
            order by e.exit_year, e.exit_period
            rows between unbounded preceding and current row
        ) as previous_exit_ord
    from budget_exit_events as e
),

{# a blank balancing account posts nothing (no fallback to the other account) #}
budget_posting_exits as (
    select
        consolidation_group, data_area_id, fiscal_year, fiscal_period, exit_year, exit_period, balancing_account,
        exit_kind, cut_date, period_treatment,
        if(previous_exit_ord = 0, toUInt32(0), previous_exit_ord + 1) as from_ord
    from budget_exit_bounds
    where balancing_account != ''
),

{# konsol#660 B1 T3: the stakes Business Disposals keep, per (disposal, Cycle), translated at the Cycle's set #}
budget_stakes as (
    select * from {{ budget_retained_stakes() }}
),

{# the (exit, Cycle) pairs a stake blocks (blank retained_interest_account, unrated currency): the exit posts nothing
   in that Cycle's consolidations, the whole event, as the actuals' disposal journal posts nothing (K2.3) #}
budget_blocked_exits as (
    select distinct consolidation_group, data_area_id, stake_year, stake_period, cycle
    from budget_stakes
    where block_rank > 0
),

budget_cycle_years as (
    select name as cycle_name, any(toUInt16(fiscal_year)) as cycle_year
    from {{ source('epm_staging', 'budget_cycles') }}
    group by name
),

exit_equity_accounts as (
    select main_account_id, max(is_equity) as equity_flag
    from {{ ref('silver_main_accounts') }}
    group by main_account_id
),

{# Every amount this model carries for E on the lines the journal reverses, per consolidation and period. #}
exit_carried_sources as (
    select
        b.consolidation_group as consolidation_group,
        b.data_area_id as data_area_id,
        toUInt16(b.fiscal_year) as src_year,
        toUInt16(b.fiscal_period) as src_period,
        b.scenario_id as scenario_id,
        b.cycle as cycle,
        b.layer as layer,
        b.reporting_currency as reporting_currency,
        b.main_account as main_account,
        b.account_name as account_name,
        toFloat64(b.group_amount) as src_amount
    from {{ ref('gold_consolidated_budget_tb') }} as b
    left join exit_equity_accounts as ea
        on ea.main_account_id = b.main_account
    where b.is_balance_sheet = 1
      and coalesce(ea.equity_flag, 0) = 0

    union all

    select
        consolidation_group, data_area_id, toUInt16(fiscal_year), toUInt16(fiscal_period),
        scenario_id, cycle, layer, reporting_currency, main_account, account_name, toFloat64(amount)
    from unbalanced_entries

    union all

    select
        consolidation_group, data_area_id, toUInt16(fiscal_year), toUInt16(fiscal_period),
        scenario_id, cycle, layer, reporting_currency, main_account, account_name, toFloat64(amount)
    from cta_entries

    union all

    select
        consolidation_group, data_area_id, toUInt16(fiscal_year), toUInt16(fiscal_period),
        scenario_id, cycle, layer, reporting_currency, 'CTA', 'CTA', toFloat64(-cta_share)
    from journal
    where abs(cta_share) > 0.000001

    union all

    select
        consolidation_group, data_area_id, toUInt16(fiscal_year), toUInt16(fiscal_period),
        scenario_id, cycle, layer, reporting_currency, nci_account, nci_name, toFloat64(result_share + cta_share)
    from journal
    where abs(result_share + cta_share) > 0.000001
),

{# the to-date carried amount per exit, consolidation and account: every period up to AND including P, by
   tuple, from the lower bound; only consolidations whose Cycle's fiscal year is P's year #}
exit_carried as (
    select
        x.consolidation_group as consolidation_group,
        x.data_area_id as data_area_id,
        x.fiscal_year as fiscal_year,
        x.fiscal_period as fiscal_period,
        x.exit_year as exit_year,
        x.exit_period as exit_period,
        x.balancing_account as balancing_account,
        s.scenario_id as scenario_id,
        s.cycle as cycle,
        s.layer as layer,
        any(s.reporting_currency) as group_currency,
        s.main_account as main_account,
        any(s.account_name) as source_account_name,
        sum(s.src_amount) as carried_amount
    from exit_carried_sources as s
    inner join budget_posting_exits as x
        on x.consolidation_group = s.consolidation_group
        and x.data_area_id = s.data_area_id
    inner join budget_cycle_years as cy
        on cy.cycle_name = s.cycle
    where cy.cycle_year = x.exit_year
      and (s.src_year, s.src_period) <= (x.exit_year, x.exit_period)
      and toUInt32(s.src_year) * 1000 + s.src_period >= x.from_ord
      and not (x.exit_kind = 'disposal'
               and (x.consolidation_group, x.data_area_id, x.exit_year, x.exit_period, s.cycle) in (
                   select consolidation_group, data_area_id, stake_year, stake_period, cycle from budget_blocked_exits))
    group by x.consolidation_group, x.data_area_id, x.fiscal_year, x.fiscal_period, x.exit_year, x.exit_period,
             x.balancing_account, s.scenario_id, s.cycle, s.layer, s.main_account
),

exit_reversal_lines as (
    select
        consolidation_group, data_area_id, fiscal_year, fiscal_period, exit_year, exit_period, balancing_account,
        scenario_id, cycle, layer, group_currency, main_account,
        if(source_account_name != '', source_account_name, main_account) as line_account_name,
        -carried_amount as line_amount
    from exit_carried
    where abs(carried_amount) > {{ materiality_floor() }}
),

{# P's declared span: the Regular period of the calendar, as the disposal journal's deal period #}
exit_period_spans as (
    select
        toUInt16(fiscal_year) as span_year,
        toUInt16(fiscal_period) as span_period,
        min(start_date) as span_start,
        max(end_date) as span_end
    from {{ source('epm_staging', 'fiscal_periods') }}
    where period_type = 'Regular'
    group by span_year, span_period
),

{# the exits whose P&L in P is cut (Q3 a): 'Pro-rate by days' and a cut_date inside P before its last day (cut_date: the
   end of the link whose ending caused the exit, NULL where none did; konsolidat#652 review, finding 1).
   f is the share of P after the exit date (the exit day stays with the group). #}
exit_prorations as (
    select
        x.consolidation_group as consolidation_group,
        x.data_area_id as data_area_id,
        x.fiscal_year as fiscal_year,
        x.fiscal_period as fiscal_period,
        x.exit_year as exit_year,
        x.exit_period as exit_period,
        x.balancing_account as balancing_account,
        x.exit_kind as exit_kind,
        {# cut_date is Nullable(Date); the WHERE below drops a NULL, and assumeNotNull keeps the fraction a plain
           Float64, so line 105 adds no Nullable of its own. The amount column is Nullable(Float64) on main already
           (gold_consolidated_budget_tb.group_amount), measured in the live A/B on 5 Dec 2026. #}
        {{ partial_period_removed_fraction('disposal', 'assumeNotNull(x.cut_date)', 'sp.span_start', 'sp.span_end') }} as removed_fraction
    from budget_posting_exits as x
    inner join exit_period_spans as sp
        on sp.span_year = x.exit_year
        and sp.span_period = x.exit_period
    where x.period_treatment = 'Pro-rate by days'
      and x.cut_date >= sp.span_start
      and x.cut_date < sp.span_end
),

{# line (105): -(group_amount x f) per P&L account and dimension slice of E in P, per consolidation whose
   Cycle's fiscal year is P's year (gold_business_disposal_journal.post_disposal_pnl_lines). #}
exit_pnl_lines as (
    select
        x.consolidation_group as consolidation_group,
        x.data_area_id as data_area_id,
        x.fiscal_year as fiscal_year,
        x.fiscal_period as fiscal_period,
        x.exit_year as exit_year,
        x.exit_period as exit_period,
        x.balancing_account as balancing_account,
        p.scenario_id as scenario_id,
        p.cycle as cycle,
        p.layer as layer,
        p.pnl_currency as group_currency,
        p.main_account as main_account,
        p.pnl_account_name as line_account_name,
        {{ dim_select(prefix='p.', dims=get_budget_dimensions(), trailing=true) }}
        -(p.pnl_amount * x.removed_fraction) as line_amount
    from exit_prorations as x
    inner join (
        select
            consolidation_group,
            data_area_id,
            toUInt16(fiscal_year) as pnl_year,
            toUInt16(fiscal_period) as pnl_period,
            scenario_id,
            cycle,
            layer,
            main_account,
            {{ dim_select(dims=get_budget_dimensions(), trailing=true) }}
            any(reporting_currency) as pnl_currency,
            any(account_name) as pnl_account_name,
            sum(toFloat64(group_amount)) as pnl_amount
        from {{ ref('gold_consolidated_budget_tb') }}
        where is_pnl = 1
        group by consolidation_group, data_area_id, pnl_year, pnl_period, scenario_id, cycle, layer, main_account
                 {{ dim_group_by(dims=get_budget_dimensions(), leading=true) }}
    ) as p
        on p.consolidation_group = x.consolidation_group
        and p.data_area_id = x.data_area_id
        and p.pnl_year = x.exit_year
        and p.pnl_period = x.exit_period
    inner join budget_cycle_years as cy
        on cy.cycle_name = p.cycle
    where cy.cycle_year = x.exit_year
      and abs(p.pnl_amount * x.removed_fraction) > {{ materiality_floor() }}
      and not (x.exit_kind = 'disposal'
               and (x.consolidation_group, x.data_area_id, x.exit_year, x.exit_period, p.cycle) in (
                   select consolidation_group, data_area_id, stake_year, stake_period, cycle from budget_blocked_exits))
),

{# konsol#660 B1 review, finding 1: the one layer each (exit, consolidation) books its stake in (header, line 106).
   E's carried layers in that consolidation, ranked: 'base', 'challenge', 'management', 'board', then any other by
   name. A consolidation E has no carried row in is absent here, and books in 'base' (exit_stake_booked). #}
exit_stake_layers as (
    select
        consolidation_group, data_area_id, exit_year, exit_period, scenario_id, cycle,
        argMin(layer, (if(indexOf(['base', 'challenge', 'management', 'board'], layer) = 0, toUInt8(99),
                          toUInt8(indexOf(['base', 'challenge', 'management', 'board'], layer))), layer)) as stake_layer
    from exit_carried
    group by consolidation_group, data_area_id, exit_year, exit_period, scenario_id, cycle
),

budget_cycle_scenarios as (
    select name as cycle_name, any(scenario_id) as cycle_scenario
    from {{ source('epm_staging', 'budget_cycles') }}
    group by name
),

{# line (106), konsol#660 B1 T3 and review findings 1-2: the stake booked once per 'disposal' exit and consolidation,
   in every approved Cycle of P's year (budget_stakes), whether or not E has budget rows in it, in the one stake layer.
   A blocked (exit, Cycle) books nothing, as its lines 0 and 105. join_use_nulls=0: an unmatched stake layer is ''.
   Summed per exit and consolidation, so two disposals of E in one period are one line. #}
exit_stake_booked as (
    select
        x.consolidation_group as consolidation_group,
        x.data_area_id as data_area_id,
        x.fiscal_year as fiscal_year,
        x.fiscal_period as fiscal_period,
        x.exit_year as exit_year,
        x.exit_period as exit_period,
        x.balancing_account as balancing_account,
        cs.cycle_scenario as scenario_id,
        st.cycle as cycle,
        if(sl.stake_layer != '', sl.stake_layer, 'base') as layer,
        any(st.group_currency) as group_currency,
        st.retained_account as main_account,
        max(st.retained_method = 'equity') as kept_equity,
        sum(st.stake_amount) as line_amount
    from budget_posting_exits as x
    inner join budget_stakes as st
        on st.consolidation_group = x.consolidation_group
        and st.data_area_id = x.data_area_id
        and st.stake_year = x.exit_year
        and st.stake_period = x.exit_period
    inner join budget_cycle_scenarios as cs
        on cs.cycle_name = st.cycle
    left join exit_stake_layers as sl
        on sl.consolidation_group = x.consolidation_group
        and sl.data_area_id = x.data_area_id
        and sl.exit_year = x.exit_year
        and sl.exit_period = x.exit_period
        and sl.scenario_id = cs.cycle_scenario
        and sl.cycle = st.cycle
    where x.exit_kind = 'disposal'
      and st.block_rank = 0
      and (x.consolidation_group, x.data_area_id, x.exit_year, x.exit_period, st.cycle) not in (
          select consolidation_group, data_area_id, stake_year, stake_period, cycle from budget_blocked_exits)
    group by x.consolidation_group, x.data_area_id, x.fiscal_year, x.fiscal_period, x.exit_year, x.exit_period,
             x.balancing_account, cs.cycle_scenario, st.cycle, layer, st.retained_account
),

{# konsol#660 B1 T5: every exit event of (G, E) under 'Follow ownership', every method before, with the ord of the
   latest earlier one (0 = none), to find the 'equity' exit whose window a stake's disposal exit bounds #}
budget_stake_exit_candidates as (
    select
        x.consolidation_group as consolidation_group,
        x.data_area_id as data_area_id,
        x.fiscal_year as fiscal_year,
        x.fiscal_period as fiscal_period,
        toUInt16(x.fiscal_year) as exit_year,
        toUInt16(x.fiscal_period) as exit_period,
        x.method_before as method_before,
        x.exit_kind as exit_kind,
        if(x.exit_kind = 'disposal', bp.disposal_account, bp.exit_account) as balancing_account,
        lagInFrame(toUInt32(x.fiscal_year) * 1000 + x.fiscal_period, 1, toUInt32(0)) over (
            partition by x.consolidation_group, x.data_area_id
            order by x.fiscal_year, x.fiscal_period
            rows between unbounded preceding and current row
        ) as previous_ord
    from {{ ref('gold_budget_ownership_exits') }} as x
    inner join budget_exit_policy as bp
        on bp.consolidation_group = x.consolidation_group
    where bp.exit_treatment = 'Follow ownership'
),

{# the reversal: Cr retained_interest_account by what line 106 booked, in the same consolidation and layer, in the
   later exit's period; only within the Cycle's fiscal year that booked it. A blank balancing account posts nothing, as above. #}
exit_stake_reversed as (
    select
        e.consolidation_group as consolidation_group,
        e.data_area_id as data_area_id,
        e.fiscal_year as fiscal_year,
        e.fiscal_period as fiscal_period,
        e.exit_year as exit_year,
        e.exit_period as exit_period,
        e.balancing_account as balancing_account,
        b.scenario_id as scenario_id,
        b.cycle as cycle,
        b.layer as layer,
        b.group_currency as group_currency,
        b.main_account as main_account,
        -b.line_amount as line_amount
    from budget_stake_exit_candidates as e
    inner join exit_stake_booked as b
        on b.consolidation_group = e.consolidation_group
        and b.data_area_id = e.data_area_id
    where e.method_before = 'equity'
      and e.balancing_account != ''
      and b.kept_equity = 1
      and toUInt32(b.exit_year) * 1000 + b.exit_period = e.previous_ord
      and b.exit_year = e.exit_year
),

{# lines (106) booked and reversed, with the account's name #}
exit_stake_lines as (
    select
        l.consolidation_group as consolidation_group, l.data_area_id as data_area_id,
        l.fiscal_year as fiscal_year, l.fiscal_period as fiscal_period,
        l.exit_year as exit_year, l.exit_period as exit_period, l.balancing_account as balancing_account,
        l.scenario_id as scenario_id, l.cycle as cycle, l.layer as layer, l.group_currency as group_currency,
        l.main_account as main_account,
        if(nn.account_name != '', nn.account_name, 'Retained interest at fair value') as line_account_name,
        l.line_amount as line_amount
    from (
        select consolidation_group, data_area_id, fiscal_year, fiscal_period, exit_year, exit_period, balancing_account,
               scenario_id, cycle, layer, group_currency, main_account, line_amount
        from exit_stake_booked
        union all
        select consolidation_group, data_area_id, fiscal_year, fiscal_period, exit_year, exit_period, balancing_account,
               scenario_id, cycle, layer, group_currency, main_account, line_amount
        from exit_stake_reversed
    ) as l
    left join nci_names as nn
        on nn.main_account_id = l.main_account
    where abs(l.line_amount) > {{ materiality_floor() }}
),

{# konsol#660 B2 T4: the to-date EQ_INVEST of an 'equity' exit, per consolidation and layer, reversed (header) #}
exit_equity_invest_lines as (
    select
        e.consolidation_group as consolidation_group,
        e.data_area_id as data_area_id,
        e.fiscal_year as fiscal_year,
        e.fiscal_period as fiscal_period,
        e.exit_year as exit_year,
        e.exit_period as exit_period,
        e.balancing_account as balancing_account,
        q.scenario_id as scenario_id,
        q.cycle as cycle,
        q.layer as layer,
        any(q.reporting_currency) as group_currency,
        'EQ_INVEST' as main_account,
        any(q.account_name) as line_account_name,
        -sum(toFloat64(q.amount)) as line_amount
    from budget_stake_exit_candidates as e
    inner join {{ ref('gold_budget_equity_method') }} as q
        on q.consolidation_group = e.consolidation_group
        and q.data_area_id = e.data_area_id
    inner join budget_cycle_years as cy
        on cy.cycle_name = q.cycle
    where e.method_before = 'equity'
      and e.balancing_account != ''
      and q.main_account = 'EQ_INVEST'
      and cy.cycle_year = e.exit_year
      and (toUInt16(q.fiscal_year), toUInt16(q.fiscal_period)) <= (e.exit_year, e.exit_period)
      and toUInt32(q.fiscal_year) * 1000 + q.fiscal_period > e.previous_ord
      and not (e.exit_kind = 'disposal'
               and (e.consolidation_group, e.data_area_id, e.exit_year, e.exit_period, q.cycle) in (
                   select consolidation_group, data_area_id, stake_year, stake_period, cycle from budget_blocked_exits))
    group by e.consolidation_group, e.data_area_id, e.fiscal_year, e.fiscal_period, e.exit_year, e.exit_period,
             e.balancing_account, q.scenario_id, q.cycle, q.layer
    having abs(line_amount) > {{ materiality_floor() }}
),

{# line (199): minus every other line, 105 included. Its own alias, so no WHERE re-expands an aggregate. #}
exit_balancing as (
    select
        consolidation_group, data_area_id, fiscal_year, fiscal_period, exit_year, exit_period, balancing_account,
        scenario_id, cycle, layer,
        any(group_currency) as balancing_currency,
        -sum(line_amount) as balancing_amount
    from (
        select consolidation_group, data_area_id, fiscal_year, fiscal_period, exit_year, exit_period,
               balancing_account, scenario_id, cycle, layer, group_currency, line_amount
        from exit_reversal_lines
        union all
        select consolidation_group, data_area_id, fiscal_year, fiscal_period, exit_year, exit_period,
               balancing_account, scenario_id, cycle, layer, group_currency, line_amount
        from exit_pnl_lines
        union all
        select consolidation_group, data_area_id, fiscal_year, fiscal_period, exit_year, exit_period,
               balancing_account, scenario_id, cycle, layer, group_currency, line_amount
        from exit_stake_lines
        union all
        select consolidation_group, data_area_id, fiscal_year, fiscal_period, exit_year, exit_period,
               balancing_account, scenario_id, cycle, layer, group_currency, line_amount
        from exit_equity_invest_lines
    )
    group by consolidation_group, data_area_id, fiscal_year, fiscal_period, exit_year, exit_period,
             balancing_account, scenario_id, cycle, layer
),

exit_lines as (
    select
        consolidation_group, data_area_id, fiscal_year, fiscal_period, exit_year, exit_period,
        scenario_id, cycle, layer, group_currency as line_currency,
        main_account as line_account, line_account_name, line_amount
    from exit_reversal_lines

    union all

    select
        consolidation_group, data_area_id, fiscal_year, fiscal_period, exit_year, exit_period,
        scenario_id, cycle, layer, group_currency, main_account, line_account_name, line_amount
    from exit_stake_lines

    union all

    select
        consolidation_group, data_area_id, fiscal_year, fiscal_period, exit_year, exit_period,
        scenario_id, cycle, layer, group_currency, main_account, line_account_name, line_amount
    from exit_equity_invest_lines

    union all

    select
        b.consolidation_group, b.data_area_id, b.fiscal_year, b.fiscal_period, b.exit_year, b.exit_period,
        b.scenario_id, b.cycle, b.layer, b.balancing_currency,
        b.balancing_account,
        if(nn.account_name != '', nn.account_name, 'Gain or loss on ownership exit'),
        b.balancing_amount
    from exit_balancing as b
    left join nci_names as nn
        on nn.main_account_id = b.balancing_account
    where abs(b.balancing_amount) > {{ materiality_floor() }}
),

ownership_exit as (
    select
        consolidation_group,
        data_area_id,
        fiscal_year,
        fiscal_period,
        line_account as main_account,
        line_account_name as account_name,
        {{ dim_empty_strings(dims=get_budget_dimensions(), trailing=true) }}
        scenario_id,
        cycle,
        layer,
        line_currency as reporting_currency,
        line_amount as amount,
        'ownership_exit' as adjustment_type,
        concat('EXIT_', consolidation_group, '_', data_area_id, '_', toString(exit_year), '_P',
               toString(exit_period), '_', scenario_id, '_', cycle, '_', layer) as journal_id
    from exit_lines

    union all

    {# line (105) keeps its slice #}
    select
        consolidation_group,
        data_area_id,
        fiscal_year,
        fiscal_period,
        main_account,
        line_account_name as account_name,
        {{ dim_select(dims=get_budget_dimensions(), trailing=true) }}
        scenario_id,
        cycle,
        layer,
        group_currency as reporting_currency,
        line_amount as amount,
        'ownership_exit' as adjustment_type,
        concat('EXIT_', consolidation_group, '_', data_area_id, '_', toString(exit_year), '_P',
               toString(exit_period), '_', scenario_id, '_', cycle, '_', layer) as journal_id
    from exit_pnl_lines
),

{# Layer 'equity_method' (konsol#660 B2 T3): the associates' pick-up, as gold_budget_equity_method posts it. #}
equity_method as (
    select
        consolidation_group,
        data_area_id,
        fiscal_year,
        fiscal_period,
        main_account,
        account_name,
        {{ dim_empty_strings(dims=get_budget_dimensions(), trailing=true) }}
        scenario_id,
        cycle,
        layer,
        reporting_currency,
        toFloat64(amount) as amount,
        'equity_method' as adjustment_type,
        journal_id
    from {{ ref('gold_budget_equity_method') }}
),

{# Union of the six layers; 'ic_elimination', the deal journals other than the ownership exit, and 'topside' are
   absent by decision (konsol#427, #425, #552): see the header. #}
all_layers as (
    select * from entity_balances
    union all
    select * from unbalanced_entries
    union all
    select * from cta_entries
    union all
    select * from nci_attribution
    union all
    select * from ownership_exit
    union all
    select * from equity_method
)

{# max() over the empty `refusal` is 0; a non-empty `refusal` raises with its message. #}
select * from all_layers
where (select max(refused) from refusal) = 0
