{# konsolidat#652 review, finding 4: ownership exit line 106 (post_exit_pnl, the entity's P&L after the exit date)
   INHERITS the dimension slices of the P&L it removes, as disposal line 105 does (konsolidat#245 Q2 A, decided by Deepak
   Pai on 21 Nov 2026: "inherit where derivable"; line 106 is the entity's P&L by account times the removed fraction,
   the derivation pnl_proration already slices). The exit analogue of assert_post_disposal_pnl_carries_its_slices.
   Without it, a line 106 posted on the blank slice would leave the post-exit P&L in each segment and offset it only
   on the blank slice, and every account total (assert_exit_journal_pnl_matches_treatment) would accept it.

   Judged on gold_fully_consolidated_tb, where segment P&L is read, per (group, entity, year, period, P&L account,
   slice):
       expected = -group_amount of that slice in gold_consolidated_trial_balance x removed_fraction
       modelled = the 'ownership_exit' layer on that account and slice, less the journal's gain_loss line (199),
                  which is blank and is the only other exit line a P&L account can carry
   P&L is gold_consolidated_trial_balance.is_pnl on both sides, the classification the journal reads.
   removed_fraction is re-derived from the sources: the days after the end that cut the exit period P, to P's end,
   over P's days (P's span is the declared Regular period of epm_staging.fiscal_periods; the cut is the latest link
   end on E's chain inside P, before P's last day, that no other Ownership Period on the node continues,
   macros/exit_cause_ends.sql), so the model and this test cannot share a mistake. Only exits of method full or
   proportional, in groups whose root declares 'Pro-rate by days', are judged; the sibling test judges the account
   totals and every other treatment.

   A difference of more than 0.01 on any slice is one row; the journal floors each slice at materiality_floor(), so
   a slice under it posts nothing and stays within 0.01.

   Error severity: a segment carrying P&L the group did not hold is a wrong consolidated number that every account
   total accepts.

   Fixtures: assert_post_exit_pnl_carries_its_slices.sql (two slices on one account, passes) and
   assert_post_exit_pnl_carries_its_slices.must_flag.sql (line 106 posted blank, flags 5). #}
{% set dims = var('dimensions') %}
with treatment as (
    select
        consolidation_group,
        any(partial_period_treatment) as partial_period_treatment
    from {{ source('epm_gold', 'consolidation_groups') }}
    where data_area_id = ''
    group by consolidation_group
),

periods as (
    select toUInt16(fiscal_year) as p_year, toUInt16(fiscal_period) as p_period,
        min(start_date) as period_start, max(end_date) as period_end
    from {{ source('epm_staging', 'fiscal_periods') }}
    where period_type = 'Regular'
    group by p_year, p_period
),

exit_cuts as (
    select x.consolidation_group as consolidation_group, x.data_area_id as data_area_id,
        toUInt16(x.fiscal_year) as fy, toUInt16(x.fiscal_period) as fp,
        any(pe.period_start) as span_start, any(pe.period_end) as span_end,
        max(ce.ended_on) as cut_on
    from {{ ref('gold_ownership_exits') }} as x
    inner join treatment as t
        on t.consolidation_group = x.consolidation_group
    inner join periods as pe
        on pe.p_year = toUInt16(x.fiscal_year) and pe.p_period = toUInt16(x.fiscal_period)
    inner join {{ exit_cause_ends_from_sources() }} as ce
        on ce.g = x.consolidation_group and ce.e = x.data_area_id
    where t.partial_period_treatment = 'Pro-rate by days'
      and x.method_before in ('full', 'proportional')
      and ce.ended_on >= pe.period_start and ce.ended_on < pe.period_end
    group by x.consolidation_group, x.data_area_id, x.fiscal_year, x.fiscal_period
),

exits as (
    select consolidation_group, data_area_id, fy, fp,
        toFloat64(dateDiff('day', cut_on, span_end)) / (dateDiff('day', span_start, span_end) + 1) as removed_fraction
    from exit_cuts
),

{# E's P&L accounts in P, by the consolidated trial balance's own is_pnl #}
pnl_accounts as (
    select distinct ctb.consolidation_group as consolidation_group, ctb.data_area_id as data_area_id,
        toUInt16(ctb.fiscal_year) as fy, toUInt16(ctb.fiscal_period) as fp, ctb.main_account as main_account
    from {{ ref('gold_consolidated_trial_balance') }} as ctb
    where ctb.is_pnl = 1
      and (ctb.consolidation_group, ctb.data_area_id, toUInt16(ctb.fiscal_year), toUInt16(ctb.fiscal_period)) in (
          select consolidation_group, data_area_id, fy, fp from exits
      )
),

expected as (
    select
        ctb.consolidation_group as consolidation_group,
        ctb.data_area_id as data_area_id,
        toUInt16(ctb.fiscal_year) as fy,
        toUInt16(ctb.fiscal_period) as fp,
        ctb.main_account as main_account,
        {{ dim_select(prefix='ctb.', trailing=true) }}
        -(sum(coalesce(ctb.group_amount, 0.0)) * any(x.removed_fraction)) as expected_amount,
        0.0 as model_amount
    from {{ ref('gold_consolidated_trial_balance') }} as ctb
    inner join exits as x
        on x.consolidation_group = ctb.consolidation_group
        and x.data_area_id = ctb.data_area_id
        and x.fy = toUInt16(ctb.fiscal_year)
        and x.fp = toUInt16(ctb.fiscal_period)
    where ctb.is_pnl = 1
    group by ctb.consolidation_group, ctb.data_area_id, ctb.fiscal_year, ctb.fiscal_period, ctb.main_account
             {{ dim_group_by(prefix='ctb.', leading=true) }}
),

modelled as (
    select
        consolidation_group,
        data_area_id,
        toUInt16(fiscal_year) as fy,
        toUInt16(fiscal_period) as fp,
        main_account,
        {{ dim_select(trailing=true) }}
        0.0 as expected_amount,
        toFloat64(amount) as model_amount
    from {{ ref('gold_fully_consolidated_tb') }}
    where adjustment_type = 'ownership_exit'
      and (consolidation_group, data_area_id, toUInt16(fiscal_year), toUInt16(fiscal_period), main_account) in (
          select consolidation_group, data_area_id, fy, fp, main_account from pnl_accounts
      )

    union all

    {# the gain or loss (199) is the journal's counterpart, blank by decision; take it out of the blank slice #}
    select
        consolidation_group,
        data_area_id,
        toUInt16(fiscal_year) as fy,
        toUInt16(fiscal_period) as fp,
        main_account,
        {{ dim_empty_strings(trailing=true) }}
        0.0 as expected_amount,
        -toFloat64(adjustment_amount) as model_amount
    from {{ ref('gold_ownership_exit_journal') }}
    where account_role = 'gain_loss'
      and (consolidation_group, data_area_id, toUInt16(fiscal_year), toUInt16(fiscal_period), main_account) in (
          select consolidation_group, data_area_id, fy, fp, main_account from pnl_accounts
      )
),

compared as (
    select
        consolidation_group, data_area_id, fy, fp, main_account,
        {{ dim_select(trailing=true) }}
        sum(expected_amount) as expected_total,
        sum(model_amount) as model_total
    from (
        select * from expected
        union all
        select * from modelled
    )
    group by consolidation_group, data_area_id, fy, fp, main_account
             {{ dim_group_by(leading=true) }}
)

select
    consolidation_group,
    data_area_id,
    fy as fiscal_year,
    fp as fiscal_period,
    main_account,
    {{ dim_select(trailing=true) }}
    expected_total as expected_amount,
    model_total as model_amount
from compared
where abs(model_total - expected_total) > 0.01
