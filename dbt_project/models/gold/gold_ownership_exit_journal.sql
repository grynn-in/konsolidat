{{
    config(
        materialized='table',
        engine='MergeTree()',
        order_by='tuple()'
    )
}}

{# konsolidat#335, option A (decided 14 Nov 2026 by Deepak Pai; HMD on #335): automatic derecognition when an
   Ownership Period ends without a deal. Design note: konsol .claude/memory/active/tasks-p1-round2.md, T8 (chosen
   under the 5 Nov standing rule). Task X3: the FULL method.

   One journal per exit event (G, E, P) of ownership_exits() (X1: E live in G, then not live, not ended by its own
   full Business Disposal; P is the Regular period holding the end date, #358 review F1), journal_id
   EXIT_<group>_<entity>_<FY>_<period>, adjustment_type 'ownership_exit', posted in P, in group currency, dimensions
   blank (deal journal rule, decided 3 Oct 2026). It reverses what the group carried for E through AND including P,
   as gold_business_disposal_journal line (0) does for the disposal period (decision #171 Q2 C, 10 Nov 2026: the
   deal period stays inside the window and its journal derecognises through it), read from the layers that posted
   it, and is balanced by construction. The group's balance sheet at the end of P no longer holds E (IFRS 10.25).
   P's P&L follows the group root's partial_period_treatment (konsolidat#652; decided by Deepak Pai 10 Nov 2026,
   #171 Q1 A, Q2 C, IFRS 10.B88), as line 105 of the disposal journal does (line 106 here, because 105 is the
   equity-method investment below). The lines:
     (0)   derecognised  every non-equity balance-sheet account of E: layer 1 (gold_consolidated_trial_balance,
                         group_amount, 100% for full) and the acquisition journal's opening_balance lines.
                         Equity is the chart's silver_main_accounts.is_equity, the classification
                         gold_business_disposal_journal line (0) uses.
     (101) goodwill      the acquisition journal's goodwill line(s), net of gold_goodwill_amortisation_journal
     (102) fva           the acquisition journal's fair-value adjustment line(s)
     (103) cta           the 'CTA' line: gold_fx_revaluation (100%) plus gold_nci_attribution_journal's CTA leg,
                         so the group's share is recycled to P&L and the minority's share leaves inside NCI
                         (IAS 21.48, 21.48B)
     (104) nci           the NCI the acquisition journal credited plus gold_nci_attribution_journal's NCI lines
     (199) gain_loss     the root's exit_gain_loss_account (P&L): -(sum of every other line). There are no
                         proceeds: a debit is a loss of net assets + goodwill + FVA - NCI - CTA recycled.
     (106) post_exit_pnl 'Pro-rate by days' (the root row), a cut_date inside P before P's last day, method full or
                         proportional: for every P&L account AND dimension slice of E in P (gold_consolidated_trial_balance,
                         is_pnl = 1, group_amount), -(group_amount x f), f = partial_period_removed_fraction('disposal',
                         cut_date, P start, P end), the share of P after the exit date (inclusive days: the exit day
                         stays with the group). P's span is the declared Regular period of epm_staging.fiscal_periods.
                         Line (0) removes the balances at the END of P, which include the profit earned after the exit;
                         this line takes that profit out of the operating P&L and line 199 absorbs it, so the loss is
                         measured on the net assets at the exit date. The materiality floor applies per slice. The only
                         line that carries dimensions (konsolidat#245 Q2 A, as disposal line 105); every other line is
                         blank. 'Whole period', 'Stub trial balance' (the uploaded period is the stub, used unscaled, as the
                         disposal journal), an undeclared treatment, an exit on P's last day and an equity-method associate
                         post no line 106. assert_exit_journal_pnl_matches_treatment pins it.
   cut_date is the end of the link whose ending caused the exit (macros/ownership_exits.sql; konsolidat#652 review,
   finding 1), not end_date: a link end a transfer continues, followed by a method change or a lapse, cuts nothing.
   Not here (konsol#347, open): gold_nci_attribution_journal still gives the NCI its share of the whole of P's result,
   including the days line 106 moves to the gain or loss.
   Each line is reversed on the account its source posted to, so the journal undoes exactly what was carried.
   Not reversed (IFRS 10.B98, as disposal line (0)): the equity accounts (pre-acquisition equity was eliminated;
   post-acquisition profit stays in group reserves) and the current year's P&L. Not reversed either: the
   parent's investment and the deal's settlement lines (the disposal journal leaves them too), and topside
   (a WARN names it, task X8). Layer 2 (IC) is never read: its 'left' row reverses the eliminations
   (gold_ic_reconciliation); gold_fully_consolidated_tb is never read (it unions this model).

   Methods. method_before 'full', 'proportional' (task X4) and 'equity' (task X5) post here (exit_events). An
   equity-method associate carries only the reserved pseudo-account EQ_INVEST, outside the chart
   (gold_equity_method_associates posts EQ_INCOME / EQ_INVEST per period). Its exit reverses the to-date EQ_INVEST
   (line 105) against the exit account and nothing else: no CTA leg, because that model translates every result at
   the period's Average rate and carries no revaluation. EQ_INCOME stays (the share of past results is in group
   reserves). gold_equity_method_associates stops by itself at the end: it reads gold_entity_ownership with
   consolidation_method = 'equity', which has no row for the associate from the first period it is out
   (out_fiscal_period) on; what it posted through the exit period is reversed here, so nothing is carried after the
   exit (the fixture .equity pins it).
   A retained associate (konsolidat#310 K2.4b): when the exit's window is bounded by a Business Disposal that kept a
   stake at 'equity' (retained_interest_method; the disposal is E's latest before P and no other exit of E in G falls
   after it), line 105 also reverses, on its own account, that disposal's line 106: the stake kept, booked at fair
   value on the root's retained_interest_account in the disposal period, which the window (from the disposal period
   + 1) does not reach. The equity method carried the associate on from P + 1 as EQ_INVEST on top of that stake, so
   the exit takes out both. A stake kept at 'none' is a financial asset, not an associate: its successor is not live,
   no exit is raised, and the stake stays (fixture assert_disposal_hand_table.retained_none_later_end).

   The accounts come from the group's root row (data_area_id = ''), read with any() per column as
   gold_business_disposal_journal reads it. A group without a root row, or whose root declares no
   exit_gain_loss_account, posts nothing: assert_exit_accounts_declared (X2, ERROR) names it, and
   assert_exit_derecognises_carried flags the balances left behind.

   gold_goodwill_amortisation_journal stops before P (X3c), as it stops before a disposal period.

   line_no: 0 derecognised, 101 goodwill, 102 fva, 103 cta, 104 nci, 105 equity_investment (EQ_INVEST, and the
   retained stake on its own account), 106 post_exit_pnl,
   199 gain_loss. #}

with group_policy as (
    select
        consolidation_group,
        any(exit_gain_loss_account) as exit_gain_loss_account,
        any(partial_period_treatment) as partial_period_treatment
    from {{ source('epm_gold', 'consolidation_groups') }}
    where data_area_id = ''
    group by consolidation_group
),

{# The exit events. ClickHouse inlines a WITH subquery at every reference, so the events are read from
   gold_ownership_exits (the ownership_exits() macro, materialised once; task X22), not from the macro: the
   chain below referenced it 18 times (3 method CTEs, x3 for the previous-exit and previous-disposal lookups,
   x2 for reversal_lines' two readers), each a copy of the ownership graph on the period spine, and the
   model's INSERT was OOM-killed on an empty site. Each reference here is now a scan of a small table.

   Methods. method_before 'full' (task X3: 100% of what layer 1 carried), 'proportional' (task X4: an IFRS 11
   joint operation; layer 1 already carries group_amount = translated x share of each period, nci_amount 0, so
   reversing the to-date group_amount is exactly the carried share, including after an earlier share step;
   gold_fx_revaluation's plug is on the group share too, so the 'CTA' line needs no minority leg; no goodwill,
   FVA or NCI, a deal into a joint operation is refused) and 'equity' (task X5: EQ_INVEST, line 105, against
   the exit account; no CTA leg) post here. Every method reads the same lines below and the same balancing
   line (199): the carried sources decide which lines a method has, so no method needs its own expression. #}
exit_events as (
    select
        x.consolidation_group as consolidation_group,
        x.data_area_id as data_area_id,
        toUInt16(x.fiscal_year) as fiscal_year,
        toUInt16(x.fiscal_period) as fiscal_period,
        x.method_before as method_before,
        x.end_date as end_date,
        x.cut_date as cut_date,
        gp.exit_gain_loss_account as exit_gain_loss_account,
        gp.partial_period_treatment as partial_period_treatment,
        concat('EXIT_', x.consolidation_group, '_', x.data_area_id, '_',
               toString(x.fiscal_year), '_', toString(x.fiscal_period)) as journal_id
    from {{ ref('gold_ownership_exits') }} as x
    inner join group_policy as gp
        on gp.consolidation_group = x.consolidation_group
    where gp.exit_gain_loss_account != ''
      and x.method_before in ('full', 'proportional', 'equity')
),

{# The full Business Disposals of each (G, E), as ords, for the lower bound below. #}
disposal_ords as (
    select
        consolidation_group,
        data_area_id,
        groupUniqArray(toUInt32(fiscal_year) * 1000 + fiscal_period) as ords
    from {{ ref('gold_business_disposal_journal') }}
    group by consolidation_group, data_area_id
),

{# What an earlier journal already derecognised is not carried any more: after a re-entry (the
   joint_operation_gap shape, task X7) the next exit reverses only from the period after the previous exit
   period (that exit's journal reversed everything up to and including its period), and only after the latest
   full Business Disposal of E in G before P (its journal derecognised up to and including its period), so both
   bounds are the period + 1. ord = FY x 1000 + period. Both are read in one pass over exit_events: the
   previous exit by a window over the exits of (G, E), the latest earlier disposal from that pair's disposal
   ords (join_use_nulls = 0: a pair with no disposal reads an empty array; the 0 pushed in front is the
   "none" value, as is the window's default). #}
exit_bounds as (
    select
        x.*,
        lagInFrame(toUInt32(x.fiscal_year) * 1000 + x.fiscal_period, 1, toUInt32(0)) over (
            partition by x.consolidation_group, x.data_area_id
            order by x.fiscal_year, x.fiscal_period
            rows between unbounded preceding and current row
        ) as previous_exit_ord,
        arrayMax(arrayPushFront(
            arrayFilter(o -> o < toUInt32(x.fiscal_year) * 1000 + x.fiscal_period, d.ords),
            toUInt32(0))) as disposal_ord
    from exit_events as x
    left join disposal_ords as d
        on d.consolidation_group = x.consolidation_group
        and d.data_area_id = x.data_area_id
),

{# no earlier exit or disposal reads 0, so the lower bound is 0 (all history) #}
posting_exits as (
    select
        consolidation_group, data_area_id, fiscal_year, fiscal_period, method_before, end_date, cut_date,
        exit_gain_loss_account, partial_period_treatment, journal_id, previous_exit_ord, disposal_ord,
        greatest(if(previous_exit_ord = 0, toUInt32(0), previous_exit_ord + 1),
                 if(disposal_ord = 0, toUInt32(0), disposal_ord + 1)) as from_ord
    from exit_bounds
),

{# Every amount the group carries for (G, E) on the lines this journal reverses, by period, with the line it
   becomes: the carried_amounts() macro (konsolidat#310 Q3 B, one rule shared with
   gold_business_disposal_journal). Unioned first and joined to the exits once. #}
carried_sources as (
    {{ carried_amounts() }}
),

{# the to-date carried amount per exit and line: every period up to AND including the exit period, by tuple,
   from the lower bound posting_exits sets #}
carried as (
    select
        x.consolidation_group as consolidation_group,
        x.data_area_id as data_area_id,
        x.fiscal_year as fiscal_year,
        x.fiscal_period as fiscal_period,
        x.journal_id as journal_id,
        x.end_date as end_date,
        x.exit_gain_loss_account as exit_gain_loss_account,
        s.main_account as main_account,
        s.line_no as line_no,
        s.account_role as account_role,
        any(s.account_name) as source_account_name,
        sum(s.amount) as carried_amount
    from carried_sources as s
    inner join posting_exits as x
        on x.consolidation_group = s.consolidation_group
        and x.data_area_id = s.data_area_id
    where (s.fiscal_year, s.fiscal_period) <= (x.fiscal_year, x.fiscal_period)
      and toUInt32(s.fiscal_year) * 1000 + s.fiscal_period >= x.from_ord
    group by x.consolidation_group, x.data_area_id, x.fiscal_year, x.fiscal_period, x.journal_id, x.end_date,
             x.exit_gain_loss_account, s.main_account, s.line_no, s.account_role
),

{# konsolidat#310 K2.4b: the stake an 'equity' retained disposal booked on its line 106, for the equity exit whose
   window that disposal bounds (disposal_ord after any earlier exit's). The disposal period is the journal's own;
   deal is the disposal's name, so its retained_interest_method is read from epm_staging.business_disposals. #}
retained_stakes as (
    select
        x.consolidation_group as consolidation_group,
        x.data_area_id as data_area_id,
        x.fiscal_year as fiscal_year,
        x.fiscal_period as fiscal_period,
        x.journal_id as journal_id,
        x.end_date as end_date,
        x.exit_gain_loss_account as exit_gain_loss_account,
        j.main_account as main_account,
        any(j.account_name) as source_account_name,
        sum(j.amount) as carried_amount
    from posting_exits as x
    inner join (
        select
            consolidation_group,
            data_area_id,
            toUInt32(fiscal_year) * 1000 + fiscal_period as disposal_ord,
            deal,
            main_account,
            account_name,
            toFloat64(adjustment_amount) as amount
        from {{ ref('gold_business_disposal_journal') }}
        where line_no = 106
    ) as j
        on j.consolidation_group = x.consolidation_group
        and j.data_area_id = x.data_area_id
        and j.disposal_ord = x.disposal_ord
    inner join {{ source('epm_staging', 'business_disposals') }} as bd
        on bd.name = j.deal
    where x.method_before = 'equity'
      and x.disposal_ord > x.previous_exit_ord
      and bd.retained_interest_method = 'equity'
    group by x.consolidation_group, x.data_area_id, x.fiscal_year, x.fiscal_period, x.journal_id, x.end_date,
             x.exit_gain_loss_account, j.main_account
),

reversal_lines as (
    select
        consolidation_group,
        data_area_id,
        fiscal_year,
        fiscal_period,
        journal_id,
        end_date,
        exit_gain_loss_account,
        main_account,
        source_account_name,
        -carried_amount as adjustment_amount,
        line_no,
        account_role
    from carried
    where abs(carried_amount) > {{ materiality_floor() }}

    union all

    select
        consolidation_group,
        data_area_id,
        fiscal_year,
        fiscal_period,
        journal_id,
        end_date,
        exit_gain_loss_account,
        main_account,
        source_account_name,
        -carried_amount,
        toUInt16(105),
        'equity_investment'
    from retained_stakes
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

{# the exits whose P&L in P is cut: 'Pro-rate by days' and a cut_date inside P before its last day. f is the share of
   P after the exit date (the exit day stays with the group). cut_date, not end_date (konsolidat#652 review, finding 1):
   the end of the link whose ending caused the exit; NULL where none did (a transfer continued by a lapse, a method
   change), and the WHERE below drops it, so such an exit cuts nothing. #}
exit_prorations as (
    select
        x.consolidation_group as consolidation_group,
        x.data_area_id as data_area_id,
        x.fiscal_year as fiscal_year,
        x.fiscal_period as fiscal_period,
        x.journal_id as journal_id,
        x.end_date as end_date,
        x.exit_gain_loss_account as exit_gain_loss_account,
        {# cut_date is Nullable(Date); the WHERE below drops a NULL, and assumeNotNull keeps line 106's amount, and so the
           amount column of this model, a plain Float64 #}
        {{ partial_period_removed_fraction('disposal', 'assumeNotNull(x.cut_date)', 'sp.span_start', 'sp.span_end') }} as removed_fraction
    from posting_exits as x
    inner join exit_period_spans as sp
        on sp.span_year = x.fiscal_year
        and sp.span_period = x.fiscal_period
    where x.partial_period_treatment = 'Pro-rate by days'
      and x.method_before in ('full', 'proportional')
      and x.cut_date >= sp.span_start
      and x.cut_date < sp.span_end
),

{# line (106): -(group_amount x f) per P&L account and dimension slice of E in P
   (gold_business_disposal_journal.post_disposal_pnl_lines). #}
pnl_lines as (
    select
        x.consolidation_group as consolidation_group,
        x.data_area_id as data_area_id,
        x.fiscal_year as fiscal_year,
        x.fiscal_period as fiscal_period,
        x.journal_id as journal_id,
        x.end_date as end_date,
        x.exit_gain_loss_account as exit_gain_loss_account,
        p.main_account as main_account,
        p.account_name as source_account_name,
        -(p.group_amount * x.removed_fraction) as adjustment_amount,
        toUInt16(106) as line_no,
        'post_exit_pnl' as account_role{{ dim_select(prefix='p.', leading=true) }}
    from exit_prorations as x
    inner join (
        select
            consolidation_group,
            data_area_id,
            toUInt16(fiscal_year) as pnl_year,
            toUInt16(fiscal_period) as pnl_period,
            main_account,
            any(account_name) as account_name,
            {{ dim_select(trailing=true) }}
            sum(toFloat64(coalesce(group_amount, 0.0))) as group_amount
        from {{ ref('gold_consolidated_trial_balance') }}
        where is_pnl = 1
        group by consolidation_group, data_area_id, pnl_year, pnl_period, main_account
                 {{ dim_group_by(leading=true) }}
    ) as p
        on p.consolidation_group = x.consolidation_group
        and p.data_area_id = x.data_area_id
        and p.pnl_year = x.fiscal_year
        and p.pnl_period = x.fiscal_period
    where abs(p.group_amount * x.removed_fraction) > {{ materiality_floor() }}
),

{# line (199): the counterpart of every other line, 106 included. Its own alias, so no WHERE re-expands an aggregate. #}
balancing as (
    select
        consolidation_group,
        data_area_id,
        fiscal_year,
        fiscal_period,
        journal_id,
        end_date,
        exit_gain_loss_account,
        -sum(adjustment_amount) as balancing_amount
    from (
        select consolidation_group, data_area_id, fiscal_year, fiscal_period, journal_id, end_date,
               exit_gain_loss_account, adjustment_amount
        from reversal_lines
        union all
        select consolidation_group, data_area_id, fiscal_year, fiscal_period, journal_id, end_date,
               exit_gain_loss_account, adjustment_amount
        from pnl_lines
    )
    group by consolidation_group, data_area_id, fiscal_year, fiscal_period, journal_id, end_date,
             exit_gain_loss_account
),

chart as (
    select main_account_id, any(account_name) as account_name
    from {{ ref('silver_main_accounts') }}
    group by main_account_id
),

journal as (
    select
        consolidation_group,
        data_area_id,
        fiscal_year,
        fiscal_period,
        main_account,
        if(source_account_name != '', source_account_name, main_account) as account_name,
        adjustment_amount,
        end_date,
        journal_id,
        line_no,
        account_role{{ dim_empty_strings(leading=true) }}
    from reversal_lines

    union all

    select
        consolidation_group,
        data_area_id,
        fiscal_year,
        fiscal_period,
        main_account,
        if(source_account_name != '', source_account_name, main_account) as account_name,
        adjustment_amount,
        end_date,
        journal_id,
        line_no,
        account_role{{ dim_select(leading=true) }}
    from pnl_lines

    union all

    select
        b.consolidation_group,
        b.data_area_id,
        b.fiscal_year,
        b.fiscal_period,
        b.exit_gain_loss_account,
        if(ch.account_name != '', ch.account_name, 'Gain or loss on ownership exit'),
        b.balancing_amount,
        b.end_date,
        b.journal_id,
        toUInt16(199),
        'gain_loss'{{ dim_empty_strings(leading=true) }}
    from balancing as b
    left join chart as ch
        on ch.main_account_id = b.exit_gain_loss_account
    where abs(b.balancing_amount) > {{ materiality_floor() }}
)

select
    consolidation_group,
    data_area_id,
    fiscal_year,
    toUInt8(fiscal_period) as fiscal_period,
    main_account,
    account_name,
    'ownership_exit' as adjustment_type,
    adjustment_amount,
    end_date,
    journal_id,
    line_no,
    account_role{{ dim_select(leading=true) }}
from journal
