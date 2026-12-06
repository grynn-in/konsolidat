{# carried_amounts(): what the group carries for an entity, by period, on the lines a derecognition reverses.

   konsolidat#310 Q3 B (decided 22 Nov 2026 by Deepak Pai, who took the HMD's recommendations as a whole; HMD
   on #310): ONE rule for "what the group carries for (G, E)", read by every journal that takes E out of G.
   Rejected: A (fix the disposal journal in place: two copies of one rule that can drift with no test) and C
   (the disposal as a layer over the exit journal: couples a documented deal to the bare-end model).
   Readers: gold_ownership_exit_journal (konsolidat#335, a bare end) and gold_business_disposal_journal
   (konsolidat#198, a Business Disposal). Each reader windows the rows itself: the exit journal from the
   period after the previous exit or disposal through the exit period, the disposal journal through the
   disposal period.

   One row per source row: consolidation_group, data_area_id, fiscal_year, fiscal_period (UInt16),
   main_account, account_name, amount (Float64, group currency, Dr positive), line_no, account_role. Sum by
   (main_account, line_no, account_role) over the window for the carried amount; a journal posts its negative.
     (0)   derecognised       every non-equity balance-sheet account of E: layer 1
                              (gold_consolidated_trial_balance.group_amount, 100% for full) and the acquisition
                              journal's opening_balance lines. Equity is silver_main_accounts.is_equity.
     (101) goodwill           the acquisition journal's goodwill line(s), plus gold_goodwill_amortisation_journal's
                              goodwill credits (net of amortisation)
     (102) fva                the acquisition journal's fair-value adjustment line(s)
     (103) cta                the 'CTA' line: gold_fx_revaluation (100%) plus gold_nci_attribution_journal's CTA
                              leg, so the group's share is what is carried (IAS 21.48, 21.48B)
     (104) nci                the NCI the acquisition journal credited plus gold_nci_attribution_journal's NCI
                              lines: the cumulative nci_account balance (IFRS 10.B98(a)(ii); decision 8 Nov 2026,
                              IC eliminated in full, layer 1 at 100% with an NCI line)
     (105) equity_investment  gold_equity_method_associates' EQ_INVEST (an associate), only when
                              include_equity_method is true (the exit journal). A Business Disposal is of a
                              subsidiary and its journal uses line 105 for the post-disposal P&L, so it passes
                              false, which also keeps gold_equity_method_associates out of its lineage.
   Not carried here: equity accounts (pre-acquisition equity was eliminated; post-acquisition profit stays in
   group reserves, IFRS 10.B98), the P&L, the parent's investment and the deal settlement lines, topside, and
   layer 2 (IC; its 'left' row reverses the eliminations). #}
{% macro carried_amounts(include_equity_method=true) %}
    select
        ctb.consolidation_group as consolidation_group,
        ctb.data_area_id as data_area_id,
        toUInt16(ctb.fiscal_year) as fiscal_year,
        toUInt16(ctb.fiscal_period) as fiscal_period,
        ctb.main_account as main_account,
        ctb.account_name as account_name,
        toFloat64(coalesce(ctb.group_amount, 0.0)) as amount,
        toUInt16(0) as line_no,
        'derecognised' as account_role
    from {{ ref('gold_consolidated_trial_balance') }} as ctb
    left join (
        select main_account_id, max(is_equity) as is_equity
        from {{ ref('silver_main_accounts') }}
        group by main_account_id
    ) as ea
        on ea.main_account_id = ctb.main_account
    where ctb.is_balance_sheet = 1
      and coalesce(ea.is_equity, 0) = 0

    union all

    select
        j.consolidation_group,
        j.data_area_id,
        toUInt16(j.fiscal_year),
        toUInt16(j.fiscal_period),
        j.main_account,
        j.account_name,
        toFloat64(j.adjustment_amount),
        multiIf(j.account_role = 'opening_balance', toUInt16(0), j.account_role = 'goodwill', toUInt16(101),
                j.account_role = 'fva', toUInt16(102), toUInt16(104)),
        if(j.account_role = 'opening_balance', 'derecognised', j.account_role)
    from {{ ref('gold_business_combination_journal') }} as j
    left join (
        select main_account_id, max(is_equity) as is_equity, max(is_balance_sheet) as is_balance_sheet
        from {{ ref('silver_main_accounts') }}
        group by main_account_id
    ) as ea
        on ea.main_account_id = j.main_account
    where j.account_role in ('goodwill', 'fva', 'nci')
       or (j.account_role = 'opening_balance' and coalesce(ea.is_balance_sheet, 0) = 1 and coalesce(ea.is_equity, 0) = 0)

    union all

    select
        a.consolidation_group,
        a.data_area_id,
        toUInt16(a.fiscal_year),
        toUInt16(a.fiscal_period),
        a.main_account,
        a.account_name,
        toFloat64(a.adjustment_amount),
        toUInt16(101),
        'goodwill'
    from {{ ref('gold_goodwill_amortisation_journal') }} as a
    where a.account_role = 'goodwill'

    union all

    select
        fx.consolidation_group,
        fx.data_area_id,
        toUInt16(fx.fiscal_year),
        toUInt16(fx.fiscal_period),
        fx.main_account,
        'CTA',
        toFloat64(fx.cta_amount),
        toUInt16(103),
        'cta'
    from {{ ref('gold_fx_revaluation') }} as fx

    union all

    select
        n.consolidation_group,
        n.data_area_id,
        toUInt16(n.fiscal_year),
        toUInt16(n.fiscal_period),
        n.main_account,
        n.account_name,
        toFloat64(n.amount),
        if(n.account_role = 'cta', toUInt16(103), toUInt16(104)),
        n.account_role
    from {{ ref('gold_nci_attribution_journal') }} as n
    where n.account_role in ('cta', 'nci')
{%- if include_equity_method %}

    union all

    select
        q.consolidation_group,
        q.data_area_id,
        toUInt16(q.fiscal_year),
        toUInt16(q.fiscal_period),
        q.main_account,
        q.account_name,
        toFloat64(q.amount),
        toUInt16(105),
        'equity_investment'
    from {{ ref('gold_equity_method_associates') }} as q
    where q.main_account = 'EQ_INVEST'
{%- endif %}
{% endmacro %}
