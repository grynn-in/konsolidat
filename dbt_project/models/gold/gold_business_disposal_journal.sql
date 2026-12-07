{{
    config(
        materialized='table',
        engine='MergeTree()',
        order_by='tuple()'
    )
}}

{# konsolidat#198 (design §5): the disposal journal, posted from the deal
   documents konsol submits (epm_staging.business_disposals and its proceeds
   lines; submit = approval, so every row here is a submitted disposal). One
   journal per disposal (a stake kept or not), `journal_id = DSP-<group>-<entity>-
   <disposal_date>`, in group currency, posted once in the disposal period,
   and balanced by construction: the gain or loss is the counterpart of every
   other line. assert_disposal_journal_balances proves it per journal
   and period.

   Replaces gold_disposal_adjustments' disposal_gain_loss and cta_recycling
   rows, which were one-sided P&L amounts on a pseudo-account 'DISPOSAL',
   keyed on the Ownership Period and on a month, and left the disposed
   entity's balances in the group balance sheet (#180). The accounts come
   from the group's root row in epm_gold.consolidation_groups
   (data_area_id = ''), declared in konsol; a disposal whose group has no
   root row, or whose date is outside the declared calendar, posts nothing
   here (row J7's guard names it).

   In scope: every loss of control, with nothing kept (retained_interest_pct
   = 0) or with a stake kept (retained_interest_pct > 0; konsolidat#310 K2.3,
   Q3 B, decided 5 Dec 2026 by Deepak Pai). A disposal that keeps a stake
   derecognises the WHOLE subsidiary exactly as a full sale does (lines (0) to
   (4) below: IFRS 10.25(a), B98(a)) and recognises the stake kept at its fair
   value at the date control is lost (line (106): IFRS 10.25(b),
   B98(b)(iii)); that fair value is the stake's cost on initial recognition
   as an associate or joint venture (IAS 28.32) or as a financial asset
   (IFRS 9). The gain or loss (6) absorbs it. Rejected (same decision):
   posting an 'equity' stake on EQ_INVEST, as the earlier plan said; both
   methods post to the root's declared retained_interest_account. Before
   K2.3 a disposal that kept a stake posted NOTHING here.

   The lines, from what the group carries for the entity through the
   disposal period. Lines (0) to (4) are the macro carried_amounts(), the
   one rule gold_ownership_exit_journal reads too (konsolidat#310 Q3 B,
   decided 22 Nov 2026 by Deepak Pai); each reverses the to-date carried
   amount on the account its source posted to:
     (0) derecognised   every NON-equity balance-sheet account of the entity:
                        layer 1 (gold_consolidated_trial_balance.group_amount,
                        100% for full, already in group currency) plus the
                        acquisition journal's opening_balance lines. Assets
                        are credited out, liabilities debited out: the net of
                        these lines is -(net assets at disposal). The equity
                        accounts are NOT touched: the acquisition journal
                        already eliminated the pre-acquisition equity, and
                        the profits retained since belong to the group and
                        stay in group reserves (IFRS 10.B98). The current
                        year's result up to the disposal stays in the group
                        P&L likewise; it is inside the net assets derecognised
                        here, so it is inside the gain or loss.
     (1) goodwill       Cr goodwill_account by the goodwill the entity's
                        acquisition journal(s) booked in this group, net of
                        the amortisation gold_goodwill_amortisation_journal
                        posted, which stops BEFORE the disposal period
                        (design §1: amortise "until fully amortised or
                        disposal"; row J5b stops the schedule there).
     (2) fva            Cr fair_value_adjustment_account by the fair-value
                        adjustments the acquisition booked (no FVA run-off
                        model exists, so the whole amount remains)
     (3) cta            the group's CTA line (main_account 'CTA') by -(the
                        CTA the group carries for the entity): its
                        gold_fx_revaluation plug (100%) plus
                        gold_nci_attribution_journal's CTA leg, so only the
                        group's share is recycled to P&L (IAS 21.48, 21.48B)
                        and the minority's share leaves inside line (4)
     (4) nci            Dr nci_account by the cumulative NCI balance: the NCI
                        the acquisition journal credited plus every
                        gold_nci_attribution_journal NCI line (IFRS 10.B98
                        (a)(ii)). Before konsolidat#310 this line and line (3)
                        read the acquisition NCI and the whole CTA, so a
                        partly owned subsidiary was mis-derecognised (and
                        assert_disposal_accounts_declared refused it).
     (5) proceeds       Dr disposal_proceeds_account, one line per
                        business_disposal_proceeds row translated from its
                        own currency at the disposal period's Closing rate
                        (or the header's total_proceeds, group currency, when
                        the document has no lines); the account the group
                        settles deal cash through (design §1)
     (106) retained_interest  a disposal that keeps a stake: Dr the root's
                        retained_interest_account by retained_interest_fair_value,
                        stated in retained_interest_currency and translated at the
                        disposal period's governed Closing rate (the pair
                        assert_deal_rate_resolved checks), for
                        retained_interest_method 'equity' and 'none' alike. No
                        line when nothing is kept. A stake kept with no declared
                        retained_interest_account, or in a currency with no rate,
                        stops the disposal: it posts NOTHING, never a journal
                        without the stake (that gain would be short by the
                        stake's whole fair value). assert_disposal_accounts_declared
                        and assert_deal_rate_resolved name the cause, and
                        assert_disposal_gain_loss_exists names the disposal.
                        Not here: the equity-method share of the associate's
                        result from the day after the disposal to the end of
                        the disposal period (IAS 28 applies from the date
                        significant influence starts);
                        assert_retained_associate_share_after_disposal warns on
                        it. Later periods and a later exit of the stake are
                        konsolidat#310 K2.4.
     (6) gain_loss      disposal_gain_loss_account (P&L): -(sum of every
                        other line), so a credit is a gain: proceeds + the
                        fair value of any stake kept - (net assets + goodwill
                        + FVA - NCI) + the group's CTA recycled (IFRS 10.B98(d)).

   The window (PR #424 review finding 1): lines (0) to (4) sum what was carried from the first period after the
   previous derecognition of (G, E), a Business Disposal or a bare exit (macro disposal_window_starts()), so a
   disposal after a re-entry reverses the current holding only. Before, every period from the first was read and a
   second disposal reversed the first holding again.

   Known gap, konsolidat#371 (X25; PR #424 review finding 3): the core does not re-translate the opening balance an
   acquisition's line (0) brings in (consolidation_core: the retranslation base is the in-group movements only). For a
   foreign subsidiary acquired with trial-balance history, line (0) here and line (3) are each misstated by
   OB x (C(disposal) - C(acquisition)), in opposite directions, so the gain or loss is right.
   assert_disposal_hand_table.opening_balance_rate_change pins the current values and the correct ones.

   Not derecognised (PR #424 review finding 2): the opening NCI of a LEGACY partly owned subsidiary, one owned before
   the first trial balance with no Business Combination in the group. That NCI is a topside line
   (gold_nci_attribution_journal's header) that line (4) does not read, and its pre-TB minority CTA sits in the 100%
   CTA plug. assert_disposal_accounts_declared refuses such a disposal by name (field business_combination), and
   assert_nci_derecognised_on_disposal (ERROR) checks that no NCI is left on the entity after any disposal.

   Not here: the parent's own investment line. The acquisition journal's Cr
   investment_account eliminated the parent's carrying amount against the
   acquired equity; what the parent books in its own ledger on the sale is
   the parent's business, and any difference to this group figure is a
   manual topside (design §7).

   Currency: lines (0) to (4) are what the group carries, already in group
   currency (layer 1 translated each balance, gold_fx_revaluation carries
   the difference as CTA). The proceeds lines are translated from their own
   currency to the group's reporting currency at the disposal period's
   governed Closing rate, the period mapped through rate_period_map() like
   every trial-balance translation. A line already in group currency
   translates at 1. The header's total_proceeds, used when the document has
   no lines, is translated from its proceeds_currency the same way. The
   entity's own currency must still be rated for the disposal period (row
   J9 below): an unrated entity posts nothing, as before.

   A missing rate stops the disposal, it never zeroes it (row J9, PR #203
   review 3 + 4): `disposals` keeps only the documents whose entity currency
   and every proceeds line's currency have a rate in the disposal's rate set,
   and every proceeds line is INNER JOINed from it (disposal_rates), so an
   unrated disposal posts NOTHING. Before, a LEFT JOIN miss read 0 under
   join_use_nulls = 0: an unrated proceeds currency booked proceeds 0 and a
   false loss, an unrated entity currency derecognised nothing and booked a
   false gain. assert_deal_rate_resolved names the pair (deal, from, to,
   period) before this model runs.

   Periods come from epm_staging.fiscal_periods by start_date <= date <=
   end_date, never from the month: only a Regular period holds a deal
   (deal_period_holds(): an Opening, Closing or Adjustment period sharing the
   day is skipped), so the disposal lands in the Regular period.
   Balances, journals and CTA are compared by (fiscal_year, fiscal_period)
   tuple, never by date.

     (105) post_disposal_pnl  the group's declared partial_period_treatment
                        'Pro-rate by days' (the root row), a disposal (a
                        stake kept or not, konsolidat#310 K2.3; fixture
                        assert_disposal_hand_table.retained_pro_rate)
                        dated before its period's end_date: for every P&L
                        account of the entity in the disposal period, a line
                        of -(its group_amount) x the share of the period
                        after the disposal date (partial_period_removed_
                        fraction('disposal', ...), inclusive days: the
                        disposal day stays with the group). Line (0) removes
                        the balances at the period END, so the net assets it
                        derecognises include the profit earned after the
                        disposal date; this line takes that profit out of
                        the operating P&L and the gain or loss (6) absorbs it
                        as the counterpart, so the gain is proceeds less the
                        net assets AT THE DISPOSAL DATE (IFRS 10.B88). The
                        period's total P&L is unchanged and the journal still
                        balances. 'Whole period', 'Stub trial balance' (the
                        uploaded period is the stub, used unscaled), an
                        undeclared treatment, and a disposal on the period's
                        last day post no line 105.
                        Decided by Deepak Pai: konsolidat#171, 18 Sep 2026
                        (treatment declared by the group root), 10 Nov 2026
                        Q2 C (the disposal period is inside the window).
                        Sign: adjustment_amount is Dr positive / Cr negative,
                        added to the consolidated amount.

   line_no: 0 for every derecognised line, 101 goodwill, 102 fva, 103 cta,
   104 nci, 105 post_disposal_pnl, 106 retained_interest, 110 + idx for a
   proceeds line (110 for the header figure), 199 gain_loss. #}

{# the submitted disposals: every one, a stake kept or not (konsolidat#310 K2.3; before, full disposals only) #}
with submitted_disposals as (
    select
        name,
        consolidation_group,
        disposed_entity,
        disposal_date,
        proceeds_currency,
        total_proceeds,
        toFloat64(retained_interest_pct) as retained_interest_pct,
        toFloat64(retained_interest_fair_value) as retained_interest_fair_value,
        retained_interest_currency
    from {{ source('epm_staging', 'business_disposals') }}
),

{# the group's root row, aggregated with any() per column so that a
   duplicated root row cannot double every line of the journal (row J10;
   assert_consolidation_group_root_unique names the duplicate) #}
group_policy as (
    select
        consolidation_group,
        any(reporting_currency) as reporting_currency,
        any(goodwill_account) as goodwill_account,
        any(fair_value_adjustment_account) as fair_value_adjustment_account,
        any(nci_account) as nci_account,
        any(disposal_proceeds_account) as disposal_proceeds_account,
        any(disposal_gain_loss_account) as disposal_gain_loss_account,
        any(partial_period_treatment) as partial_period_treatment,
        any(retained_interest_account) as retained_interest_account
    from {{ source('epm_gold', 'consolidation_groups') }}
    where data_area_id = ''
    group by consolidation_group
),

{# the calendar period holding the disposal date; the lowest-numbered
   Regular period whose span holds it. A range condition is not a
   ClickHouse join key, so the calendar is cross-joined and filtered. #}
disposal_period as (
    select
        bd.name as deal,
        argMin(toUInt16(fp.fiscal_year), (toUInt16(fp.fiscal_year), toUInt16(fp.fiscal_period))) as fiscal_year,
        argMin(toUInt16(fp.fiscal_period), (toUInt16(fp.fiscal_year), toUInt16(fp.fiscal_period))) as fiscal_period,
        argMin(fp.start_date, (toUInt16(fp.fiscal_year), toUInt16(fp.fiscal_period))) as period_start,
        argMin(fp.end_date, (toUInt16(fp.fiscal_year), toUInt16(fp.fiscal_period))) as period_end
    from submitted_disposals as bd
    cross join {{ source('epm_staging', 'fiscal_periods') }} as fp
    where {{ deal_period_holds('fp', 'bd.disposal_date') }}
    group by bd.name
),

entity_currency as (
    select data_area_id, any(accounting_currency) as accounting_currency
    from {{ source('epm_staging', 'entities') }}
    group by data_area_id
),

{# the disposals in scope with their group's accounts and period, before the
   rate check #}
disposals_all as (
    select
        bd.name as deal,
        bd.consolidation_group as consolidation_group,
        bd.disposed_entity as data_area_id,
        bd.disposal_date as disposal_date,
        toFloat64(bd.total_proceeds) as header_proceeds,
        bd.proceeds_currency as proceeds_currency,
        dp.fiscal_year as fiscal_year,
        dp.fiscal_period as fiscal_period,
        dp.period_start as period_start,
        dp.period_end as period_end,
        gp.partial_period_treatment as partial_period_treatment,
        if(rpm.mapped = 1, rpm.rate_year, dp.fiscal_year) as rate_year,
        if(rpm.mapped = 1, rpm.rate_period, dp.fiscal_period) as rate_period,
        ec.accounting_currency as entity_currency,
        gp.reporting_currency as reporting_currency,
        gp.goodwill_account as goodwill_account,
        gp.fair_value_adjustment_account as fair_value_adjustment_account,
        gp.nci_account as nci_account,
        gp.disposal_proceeds_account as proceeds_account,
        gp.disposal_gain_loss_account as gain_loss_account,
        bd.retained_interest_pct as retained_interest_pct,
        bd.retained_interest_fair_value as retained_interest_fair_value,
        bd.retained_interest_currency as retained_interest_currency,
        gp.retained_interest_account as retained_interest_account,
        concat('DSP-', bd.consolidation_group, '-', bd.disposed_entity, '-', toString(bd.disposal_date)) as journal_id
    from submitted_disposals as bd
    inner join group_policy as gp
        on gp.consolidation_group = bd.consolidation_group
    inner join disposal_period as dp
        on dp.deal = bd.name
    left join {{ rate_period_map() }} as rpm
        on rpm.fiscal_year = dp.fiscal_year
        and rpm.fiscal_period = dp.fiscal_period
    left join entity_currency as ec
        on ec.data_area_id = bd.disposed_entity
),

{# the governed Closing rate per (from, to, rate period); the same rows
   gold_consolidated_trial_balance translates at: the one Rate Set flagged
   is_actuals (konsol#348 S4 W2, actuals_rate_set_predicate), never a
   budget's set #}
closing_rates as (
    select
        from_currency,
        to_currency,
        toUInt16(fiscal_year) as fiscal_year,
        toUInt16(fiscal_period) as fiscal_period,
        any(toFloat64(rate)) as closing_rate
    from {{ source('epm_staging', 'group_exchange_rates') }}
    where rate_type = 'Closing'
      and {{ actuals_rate_set_predicate() }}
    group by from_currency, to_currency, fiscal_year, fiscal_period
),

proceeds_line_count as (
    select parent as deal, count() as n_lines
    from {{ source('epm_staging', 'business_disposal_proceeds') }}
    group by parent
),

{# a proceeds line whose currency has no governed Closing rate into the
   group's currency for the disposal's rate period (a line already in group
   currency needs none) #}
unrated_proceeds as (
    select d.deal as deal
    from {{ source('epm_staging', 'business_disposal_proceeds') }} as p
    inner join disposals_all as d
        on d.deal = p.parent
    where p.currency != d.reporting_currency
      and (p.currency, d.reporting_currency, d.rate_year, d.rate_period) not in (
          select from_currency, to_currency, fiscal_year, fiscal_period from closing_rates
      )
    group by d.deal
),

{# the disposals that post (row J9): the entity's currency is rated (or is
   the group currency), no proceeds line is unrated, and a document with no
   lines has a rated header currency (or a zero header, which posts no
   proceeds line anyway); and a disposal that keeps a stake (konsolidat#310
   K2.3) has a declared retained_interest_account and a rated
   retained_interest_currency (or the group currency), so line (106) cannot
   be missing from a journal that posts. Decided here once, by set membership on the rate
   keys, so that the translation joins below cannot miss; everything below
   reads this set, so an unrated disposal has no line at all. The rate sets
   are IN-subqueries, not joins: ClickHouse inlines a WITH subquery at every
   reference, and this CTE is read nine times below, so every join layered
   into it is multiplied by nine. NOT IN / IN rather than a LEFT JOIN null
   test (join_use_nulls = 0). #}
disposals as (
    select
        d.deal as deal,
        d.consolidation_group as consolidation_group,
        d.data_area_id as data_area_id,
        d.disposal_date as disposal_date,
        d.header_proceeds as header_proceeds,
        d.proceeds_currency as proceeds_currency,
        d.fiscal_year as fiscal_year,
        d.fiscal_period as fiscal_period,
        d.period_start as period_start,
        d.period_end as period_end,
        d.partial_period_treatment as partial_period_treatment,
        d.rate_year as rate_year,
        d.rate_period as rate_period,
        d.entity_currency as entity_currency,
        d.reporting_currency as reporting_currency,
        d.goodwill_account as goodwill_account,
        d.fair_value_adjustment_account as fair_value_adjustment_account,
        d.nci_account as nci_account,
        d.proceeds_account as proceeds_account,
        d.gain_loss_account as gain_loss_account,
        d.retained_interest_pct as retained_interest_pct,
        d.retained_interest_fair_value as retained_interest_fair_value,
        d.retained_interest_currency as retained_interest_currency,
        d.retained_interest_account as retained_interest_account,
        d.journal_id as journal_id
    from disposals_all as d
    left join proceeds_line_count as lc
        on lc.deal = d.deal
    where (
            d.entity_currency = d.reporting_currency
            or (d.entity_currency, d.reporting_currency, d.rate_year, d.rate_period) in (
                select from_currency, to_currency, fiscal_year, fiscal_period from closing_rates
            )
          )
      and d.deal not in (select deal from unrated_proceeds)
      and (
            coalesce(lc.n_lines, 0) > 0
            or abs(d.header_proceeds) <= {{ materiality_floor() }}
            or d.proceeds_currency = d.reporting_currency
            or (d.proceeds_currency, d.reporting_currency, d.rate_year, d.rate_period) in (
                select from_currency, to_currency, fiscal_year, fiscal_period from closing_rates
            )
          )
      and (
            d.retained_interest_pct <= 0.0
            or (
                d.retained_interest_account != ''
                and (
                    d.retained_interest_currency = d.reporting_currency
                    or (d.retained_interest_currency, d.reporting_currency, d.rate_year, d.rate_period) in (
                        select from_currency, to_currency, fiscal_year, fiscal_period from closing_rates
                    )
                )
            )
          )
),

{# the rates a posting disposal translates at: the governed Closing rates
   into the group's currency for its rate period, plus 1 for the group
   currency itself (a governed row quoting the group currency against itself
   is left out, so it cannot double a line). Every translation below INNER
   JOINs this set on the line's currency; `disposals` guarantees the hit, and
   the INNER JOIN guarantees that a miss could still never read as 0. #}
disposal_rates as (
    select
        d.deal as deal,
        cr.from_currency as from_currency,
        cr.closing_rate as rate
    from disposals as d
    inner join closing_rates as cr
        on cr.to_currency = d.reporting_currency
        and cr.fiscal_year = d.rate_year
        and cr.fiscal_period = d.rate_period
    where cr.from_currency != d.reporting_currency

    union all

    select
        deal,
        reporting_currency as from_currency,
        1.0 as rate
    from disposals
),

{# line (5): the proceeds lines, each translated from its own currency #}
proceeds_lines as (
    select
        d.deal as deal,
        p.idx as idx,
        p.component as component,
        toFloat64(p.amount) * r.rate as amount
    from {{ source('epm_staging', 'business_disposal_proceeds') }} as p
    inner join disposals as d
        on d.deal = p.parent
    inner join disposal_rates as r
        on r.deal = d.deal
        and r.from_currency = p.currency
),

{# the header's total_proceeds, stated in proceeds_currency
   (_staging__sources.yml), translated the same way (a zero header posts no
   line). Named apart from the header_proceeds column: ClickHouse reads a
   CTE name inside an expression as a scalar subquery. #}
header_proceeds_rated as (
    select
        d.deal as deal,
        d.header_proceeds * r.rate as amount
    from disposals as d
    inner join disposal_rates as r
        on r.deal = d.deal
        and r.from_currency = d.proceeds_currency
    where abs(d.header_proceeds) > {{ materiality_floor() }}
),

{# lines (0) and (101)-(104): what the group carries for the entity through the disposal period, read from
   carried_amounts() (konsolidat#310 Q3 B, decided 22 Nov 2026 by Deepak Pai: one rule, shared with
   gold_ownership_exit_journal; rejected A, fixing this journal in place, and C, a layer over the exit journal).
   Every period up to AND including the disposal period, by tuple, from the period disposal_window_starts() gives
   (PR #424 review finding 1): the period after the previous Business Disposal of (G, E), or the period after its
   latest exit period P_x (not its first period out: re-review finding 1, a year-end exit leaves P13/P14/P0 rows
   carried), whichever is later. What an earlier disposal or exit journal reversed is not carried any more, so
   a disposal after a re-entry reverses the current holding only; with no earlier one, all history. Fixtures
   assert_disposal_hand_table.reentry_after_disposal, .reentry_after_exit and .reentry_after_year_end_exit. The macro's goodwill reads the amortisation
   journal through the disposal period; that journal stops before it (row J5b), so this is the amortisation
   posted BEFORE the disposal period, as before. EQ_INVEST is not read (include_equity_method=false): line 105
   of this journal is the post-disposal P&L. Each line is posted on the account its source posted to: the
   goodwill, FVA and NCI on the root's declared accounts (the acquisition and attribution journals post there),
   the CTA on 'CTA', line (0) on the entity's own accounts. #}
carried as (
    select
        d.deal as deal,
        s.main_account as main_account,
        s.line_no as line_no,
        s.account_role as account_role,
        any(s.account_name) as source_account_name,
        sum(s.amount) as carried_amount
    from ({{ carried_amounts(include_equity_method=false) }}) as s
    inner join disposals as d
        on d.consolidation_group = s.consolidation_group
        and d.data_area_id = s.data_area_id
    inner join {{ disposal_window_starts() }} as w
        on w.deal = d.deal
    where (s.fiscal_year, s.fiscal_period) <= (d.fiscal_year, d.fiscal_period)
      and toUInt32(s.fiscal_year) * 1000 + toUInt32(s.fiscal_period) >= w.from_ord
    group by d.deal, s.main_account, s.line_no, s.account_role
),

{# line (5): one line per proceeds row, or the header figure when the
   document has none #}
proceeds_raw as (
    select
        d.deal as deal,
        d.consolidation_group as consolidation_group,
        d.data_area_id as data_area_id,
        d.fiscal_year as fiscal_year,
        d.fiscal_period as fiscal_period,
        d.disposal_date as disposal_date,
        d.journal_id as journal_id,
        d.proceeds_account as line_account,
        pl.amount as line_amount,
        toUInt16(110 + pl.idx) as line_no,
        'proceeds' as account_role,
        concat('Disposal proceeds: ', pl.component) as default_name
    from proceeds_lines as pl
    inner join disposals as d
        on d.deal = pl.deal
    where abs(pl.amount) > {{ materiality_floor() }}

    union all

    select
        d.deal as deal,
        d.consolidation_group as consolidation_group,
        d.data_area_id as data_area_id,
        d.fiscal_year as fiscal_year,
        d.fiscal_period as fiscal_period,
        d.disposal_date as disposal_date,
        d.journal_id as journal_id,
        d.proceeds_account as line_account,
        hp.amount as line_amount,
        toUInt16(110) as line_no,
        'proceeds' as account_role,
        'Disposal proceeds' as default_name
    from disposals as d
    inner join header_proceeds_rated as hp
        on hp.deal = d.deal
    left join proceeds_line_count as pc
        on pc.deal = d.deal
    where coalesce(pc.n_lines, 0) = 0
      and abs(hp.amount) > {{ materiality_floor() }}
),

{# line (106): the stake kept, at its fair value translated from retained_interest_currency at the disposal
   period's Closing rate, on the root's retained_interest_account, for 'equity' and 'none' alike (konsolidat#310 K2.3,
   Q3 B; Deepak Pai, 5 Dec 2026). IFRS 10.25(b) and B98(b)(iii): the investment retained in the former subsidiary is
   recognised at its fair value at the date control is lost; IAS 28.32: for an associate that fair value is its cost
   on initial recognition. A fair value of 0 posts no line (assert_retained_interest_valued warns on it). #}
retained_raw as (
    select
        d.deal as deal,
        d.consolidation_group as consolidation_group,
        d.data_area_id as data_area_id,
        d.fiscal_year as fiscal_year,
        d.fiscal_period as fiscal_period,
        d.disposal_date as disposal_date,
        d.journal_id as journal_id,
        d.retained_interest_account as line_account,
        d.retained_interest_fair_value * r.rate as line_amount,
        toUInt16(106) as line_no,
        'retained_interest' as account_role,
        'Retained interest at fair value on loss of control' as default_name
    from disposals as d
    inner join disposal_rates as r
        on r.deal = d.deal
        and r.from_currency = d.retained_interest_currency
    where d.retained_interest_pct > 0.0
      and abs(d.retained_interest_fair_value * r.rate) > {{ materiality_floor() }}
),

{# chart names for the declared accounts; the default name when the chart
   lacks the code #}
chart as (
    select main_account_id, any(account_name) as account_name
    from {{ ref('silver_main_accounts') }}
    group by main_account_id
),

{# lines (0) and (101)-(104), reversed: the journal posts the negative of what is carried. Line (0) keeps the
   source's account name; the others take the chart's name, or a default when the chart lacks the code.
   carried_amounts() unions Nullable sources, so carried_amount is Nullable(Float64); the materiality filter below
   drops a NULL (abs(NULL) > x is NULL), so assumeNotNull keeps adjustment_amount Float64, the type main shipped
   (aquila-bike live A/B on PR #424: the column had turned Nullable with 0 NULLs). #}
carried_raw as (
    select
        d.deal as deal,
        d.consolidation_group as consolidation_group,
        d.data_area_id as data_area_id,
        d.fiscal_year as fiscal_year,
        d.fiscal_period as fiscal_period,
        d.disposal_date as disposal_date,
        d.journal_id as journal_id,
        c.main_account as line_account,
        -assumeNotNull(c.carried_amount) as line_amount,
        c.line_no as line_no,
        c.account_role as account_role,
        multiIf(c.line_no = 0, if(c.source_account_name != '', c.source_account_name, c.main_account),
                c.line_no = 101, 'Goodwill derecognised on disposal',
                c.line_no = 102, 'Fair value adjustments derecognised on disposal',
                c.line_no = 103, 'CTA recycled on disposal',
                'Non-controlling interest derecognised on disposal') as default_name
    from carried as c
    inner join disposals as d
        on d.deal = c.deal
    where abs(c.carried_amount) > {{ materiality_floor() }}
),

carried_and_proceeds_raw as (
    select * from carried_raw
    union all
    select * from proceeds_raw
    union all
    select * from retained_raw
),

fixed_lines as (
    select
        l.deal as deal,
        l.consolidation_group as consolidation_group,
        l.data_area_id as data_area_id,
        l.fiscal_year as fiscal_year,
        l.fiscal_period as fiscal_period,
        l.line_account as main_account,
        if(l.line_no != 0 and ch.account_name != '', ch.account_name, l.default_name) as account_name,
        l.line_amount as adjustment_amount,
        l.disposal_date as disposal_date,
        l.journal_id as journal_id,
        l.line_no as line_no,
        l.account_role as account_role{{ dim_empty_strings(leading=true) }}
    from carried_and_proceeds_raw as l
    left join chart as ch
        on ch.main_account_id = l.line_account
),

{# line (105): the entity's P&L after the disposal date, taken out of the
   operating accounts under 'Pro-rate by days' (see the header). The P&L
   accounts are the entity's rows in gold_consolidated_trial_balance for the
   disposal period (is_pnl = 1, group_amount); a fraction of 0 (disposal on
   the period's last day) posts nothing.
   konsolidat#245 Q2 A (Deepak Pai, 21 Nov 2026): one line per account AND
   dimension slice, so each slice gives up its own post-disposal P&L, the same
   derivation and the same inheritance as pnl_proration
   (gold_acquisition_adjustments). The materiality floor applies per slice, as
   it does there. Every other line of the journal is blank: the documents carry
   no dimension. Rejected: B, line 105 blank, which left the post-disposal P&L
   in each segment and offset it only on the blank slice.
   assert_post_disposal_pnl_carries_its_slices pins it. #}
post_disposal_pnl_lines as (
    select
        d.deal as deal,
        d.consolidation_group as consolidation_group,
        d.data_area_id as data_area_id,
        d.fiscal_year as fiscal_year,
        d.fiscal_period as fiscal_period,
        p.main_account as main_account,
        p.account_name as account_name,
        -(p.group_amount * {{ partial_period_removed_fraction('disposal', 'd.disposal_date', 'd.period_start', 'd.period_end') }}) as adjustment_amount,
        d.disposal_date as disposal_date,
        d.journal_id as journal_id,
        toUInt16(105) as line_no,
        'post_disposal_pnl' as account_role{{ dim_select(prefix='p.', leading=true) }}
    from disposals as d
    inner join (
        select
            consolidation_group,
            data_area_id,
            toUInt16(fiscal_year) as fiscal_year,
            toUInt16(fiscal_period) as fiscal_period,
            main_account,
            any(account_name) as account_name,
            {{ dim_select(trailing=true) }}
            sum(coalesce(group_amount, 0.0)) as group_amount
        from {{ ref('gold_consolidated_trial_balance') }}
        where is_pnl = 1
        group by consolidation_group, data_area_id, fiscal_year, fiscal_period, main_account
                 {{ dim_group_by(leading=true) }}
    ) as p
        on p.consolidation_group = d.consolidation_group
        and p.data_area_id = d.data_area_id
        and p.fiscal_year = d.fiscal_year
        and p.fiscal_period = d.fiscal_period
    where d.partial_period_treatment = 'Pro-rate by days'
      and d.disposal_date < d.period_end
      and abs(p.group_amount * {{ partial_period_removed_fraction('disposal', 'd.disposal_date', 'd.period_start', 'd.period_end') }}) > {{ materiality_floor() }}
),

other_lines as (
    select * from fixed_lines
    union all
    select * from post_disposal_pnl_lines
),

{# line (6): the counterpart of everything else. Its own alias, so no HAVING
   or WHERE re-expands an aggregate. #}
balancing as (
    select
        deal,
        -sum(adjustment_amount) as balancing_amount
    from other_lines
    group by deal
),

gain_loss_lines as (
    select
        d.deal as deal,
        d.consolidation_group as consolidation_group,
        d.data_area_id as data_area_id,
        d.fiscal_year as fiscal_year,
        d.fiscal_period as fiscal_period,
        d.gain_loss_account as main_account,
        if(ch.account_name != '', ch.account_name, 'Gain or loss on disposal') as account_name,
        b.balancing_amount as adjustment_amount,
        d.disposal_date as disposal_date,
        d.journal_id as journal_id,
        toUInt16(199) as line_no,
        'gain_loss' as account_role{{ dim_empty_strings(leading=true) }}
    from balancing as b
    inner join disposals as d
        on d.deal = b.deal
    left join chart as ch
        on ch.main_account_id = d.gain_loss_account
    where abs(b.balancing_amount) > {{ materiality_floor() }}
),

journal as (
    select * from other_lines
    union all
    select * from gain_loss_lines
)

select
    consolidation_group,
    data_area_id,
    fiscal_year,
    toUInt8(fiscal_period) as fiscal_period,
    main_account,
    account_name,
    'disposal' as adjustment_type,
    adjustment_amount,
    disposal_date,
    journal_id,
    line_no,
    account_role,
    deal{{ dim_select(leading=true) }}
from journal
