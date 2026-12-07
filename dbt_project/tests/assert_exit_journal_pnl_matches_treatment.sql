{# konsolidat#652 (konsol#652): the exit period's P&L of a bare ownership exit follows the group root's declared
   partial_period_treatment, as the disposal journal's line 105 does for a Business Disposal.
   Decided by Deepak Pai: 10 Nov 2026 (#171 Q1 A, Q2 C: the exit-period P&L follows the declared treatment,
   IFRS 10.B88).
   Severity ERROR (the dbt default): a P&L that keeps the days after the entity left the group is a wrong
   consolidated figure.

   The expectation is computed here from the sources, never through partial_period_removed_fraction(): the cut, the
   Regular period that holds it and that period's declared span are re-derived from epm_staging.fiscal_periods and
   the ownership sources (macros/exit_cause_ends.sql), so the model and this test cannot share a mistake.

   Scope: every exit event (G, E, P) of gold_ownership_exits whose method before is 'full' or 'proportional', in
   a group whose root row (data_area_id = '') declares partial_period_treatment exactly 'Pro-rate by days', with an
   end that cut a Regular period before its last day; that period is P, and the journal must post line 106 there.
   'Whole period', 'Stub trial balance' (the uploaded period is the stub, used unscaled, as the disposal journal), an
   undeclared treatment and an exit on P's last day expect no line.
   The rule, per P&L account AND dimension slice of E in P (gold_consolidated_trial_balance, group_amount):
       expected = -(group_amount x f),  f = the days after the cut / the days of P (the day of the cut stays with
       the group).
   The cut is the end of the link whose ending took E out of the group, re-derived from the sources below; a link
   end a successor or a transfer continues, a method change and a lapsed declaration cut nothing.
   The model's amount is the lines of gold_ownership_exit_journal with account_role 'post_exit_pnl' (line 106;
   line 105 of this journal is the equity-method investment). Compared per slice within 0.01, as
   assert_post_disposal_pnl_carries_its_slices compares (konsolidat#652 review, finding 2): the journal floors each
   slice at materiality_floor(), so a slice under it posts nothing; summed, several such slices could exceed the
   floor and flag an ERROR that skips the chain downstream. Fixtures: assert_exit_journal_pnl_matches_treatment.*.sql.
   Hand figures (konsolidat#310 K2.4 review, finding 1; compiled only under var fixture_tests): a descendant that steps to
   equity because an ancestor's disposal kept an 'equity' stake (K2.4d) is cut on that disposal date, although the
   stake's successor Ownership Period continues the ancestor's link. Fixture
   assert_disposal_hand_table.retained_equity_with_descendants_pro_rate (E3: ZZQA sold on 2026-02-15, ZZQB's revenue
   of -40 in February): ZZQB's line 106 on ZZ4000 is +40 x 13/28 = +18.571429. Judged on its own, per account summed
   over the slices, so a model and a re-derivation that agree on no cut still flag. K2.4 re-review, finding 2: fixture
   .retained_equity_dead_path (ZZKB moved from ZZKA to ZZKX on 31 Jan, ZZKA sold on 15 Feb keeping 'equity', ZZKB's link
   under ZZKX ended on 10 Feb): the cut is 10 Feb, line 106 on ZZ4000 +40 x 18/28 = +25.714286. #}
with policy as (
    select consolidation_group,
        any(partial_period_treatment) as partial_period_treatment
    from {{ source('epm_gold', 'consolidation_groups') }}
    where data_area_id = ''
    group by consolidation_group
),

{# The end that cut the exit and the period it cuts, both re-derived from the sources (konsolidat#652 review, finding 1;
   re-review, finding 1; macros/exit_cause_ends.sql): a link end on E's chain that no other Ownership Period on the same
   node picks up the next day, in the exit's window, before the last day of the Regular period that holds it. The
   period is found from the calendar, not read from the model's P, so a model that posts the exit in another period
   flags here. A transfer, a method change or a lapsed declaration cuts nothing. #}
exit_cuts as (
    select x.consolidation_group as consolidation_group, x.data_area_id as data_area_id,
        c.cut_year as p_year, c.cut_period as p_period,
        c.span_start as span_start, c.span_end as span_end, c.cut_on as cut_on
    from {{ ref('gold_ownership_exits') }} as x
    inner join policy as p
        on p.consolidation_group = x.consolidation_group
    inner join {{ exit_cuts_from_sources(ref('gold_ownership_exits')) }} as c
        on c.g = x.consolidation_group and c.e = x.data_area_id
        and c.out_year = toUInt16(x.out_fiscal_year) and c.out_period = toUInt16(x.out_fiscal_period)
    where p.partial_period_treatment = 'Pro-rate by days'
      and x.method_before in ('full', 'proportional')
),

exits as (
    select consolidation_group, data_area_id, p_year, p_period,
        toFloat64(dateDiff('day', cut_on, span_end)) / (dateDiff('day', span_start, span_end) + 1) as removed
    from exit_cuts
),

{# P&L is gold_consolidated_trial_balance.is_pnl on both sides, the classification line 106 reads (konsolidat#652 review,
   finding 3): E's P&L accounts in P #}
pnl_accounts as (
    select distinct consolidation_group, data_area_id, toUInt16(fiscal_year) as p_year,
        toUInt16(fiscal_period) as p_period, main_account
    from {{ ref('gold_consolidated_trial_balance') }}
    where is_pnl = 1
),

expected as (
    select c.consolidation_group as consolidation_group, c.data_area_id as data_area_id,
        c.p_year as p_year, c.p_period as p_period, c.main_account as main_account,
        {{ dim_select(prefix='c.', trailing=true) }}
        -(sum(c.group_amount) * any(x.removed)) as expected_amount, toFloat64(0) as actual_amount
    from (
        select consolidation_group, data_area_id, toUInt16(fiscal_year) as p_year, toUInt16(fiscal_period) as p_period,
            main_account,
            {{ dim_select(trailing=true) }}
            toFloat64(coalesce(group_amount, 0.0)) as group_amount
        from {{ ref('gold_consolidated_trial_balance') }}
        where is_pnl = 1
    ) as c
    inner join exits as x
        on x.consolidation_group = c.consolidation_group and x.data_area_id = c.data_area_id
        and x.p_year = c.p_year and x.p_period = c.p_period
    group by c.consolidation_group, c.data_area_id, c.p_year, c.p_period, c.main_account
             {{ dim_group_by(prefix='c.', leading=true) }}
),

actual as (
    select consolidation_group, data_area_id, toUInt16(fiscal_year) as p_year, toUInt16(fiscal_period) as p_period,
        main_account,
        {{ dim_select(trailing=true) }}
        toFloat64(0) as expected_amount, sum(toFloat64(adjustment_amount)) as actual_amount
    from {{ ref('gold_ownership_exit_journal') }}
    where account_role = 'post_exit_pnl'
      and (consolidation_group, data_area_id, toUInt16(fiscal_year), toUInt16(fiscal_period), main_account) in (
          select consolidation_group, data_area_id, p_year, p_period, main_account from pnl_accounts
      )
    group by consolidation_group, data_area_id, p_year, p_period, main_account
             {{ dim_group_by(leading=true) }}
),

both_sides as (
    select * from expected
    union all
    select * from actual
)

select 'exit-period P&L does not follow the treatment' as check_name,
    consolidation_group, data_area_id as exited_entity, p_year, p_period, main_account,
    {{ dim_select(trailing=true) }}
    sum(expected_amount) as expected_total, sum(actual_amount) as actual_total
from both_sides
group by consolidation_group, data_area_id, p_year, p_period, main_account
         {{ dim_group_by(leading=true) }}
having abs(actual_total - expected_total) > 0.01
{%- if var('fixture_tests', false) %}

union all

select 'exit-period P&L differs from the hand figure' as check_name,
    consolidation_group, data_area_id as exited_entity, p_year, p_period, main_account,
    {{ dim_empty_strings(trailing=true) }}
    sum(hand_amount) as expected_total, sum(journal_amount) as actual_total
from (
    select * from (
        select 'ZZRG' as consolidation_group, 'ZZQB' as data_area_id, toUInt16(2026) as p_year, toUInt16(2) as p_period,
            'ZZ4000' as main_account, toFloat64(40.0 * 13 / 28) as hand_amount, toFloat64(0) as journal_amount
    )
    where 'ZZQA' in (select disposed_entity from {{ source('epm_staging', 'business_disposals') }})

    union all

    {# K2.4 re-review, finding 2: fixture .retained_equity_dead_path. ZZKB left ZZKA for ZZKX on 2026-01-31, ZZKA's
       retained-equity disposal on 15 Feb is on a dead path, so ZZKB's own end on 10 Feb is the cut: +40 x 18/28 #}
    select * from (
        select 'ZZKH' as consolidation_group, 'ZZKB' as data_area_id, toUInt16(2026) as p_year, toUInt16(2) as p_period,
            'ZZ4000' as main_account, toFloat64(40.0 * 18 / 28) as hand_amount, toFloat64(0) as journal_amount
    )
    where 'ZZKA' in (select disposed_entity from {{ source('epm_staging', 'business_disposals') }})

    union all

    select consolidation_group, data_area_id, toUInt16(fiscal_year), toUInt16(fiscal_period), main_account,
        toFloat64(0), toFloat64(adjustment_amount)
    from {{ ref('gold_ownership_exit_journal') }}
    where account_role = 'post_exit_pnl'
      and consolidation_group = 'ZZRG' and data_area_id = 'ZZQB'
      and 'ZZQA' in (select disposed_entity from {{ source('epm_staging', 'business_disposals') }})

    union all

    select consolidation_group, data_area_id, toUInt16(fiscal_year), toUInt16(fiscal_period), main_account,
        toFloat64(0), toFloat64(adjustment_amount)
    from {{ ref('gold_ownership_exit_journal') }}
    where account_role = 'post_exit_pnl'
      and consolidation_group = 'ZZKH' and data_area_id = 'ZZKB'
      and 'ZZKA' in (select disposed_entity from {{ source('epm_staging', 'business_disposals') }})
)
group by consolidation_group, data_area_id, p_year, p_period, main_account
having abs(actual_total - expected_total) > 0.01
{%- endif %}
