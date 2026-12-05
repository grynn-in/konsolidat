{# konsol#552 step 1. Decision: Deepak Pai, 18 Nov 2026 C (budget_exit_treatment declared per group, no default; a build
   with an exit inside an approved Cycle's year and no declaration on the root is an ERROR, the pattern of
   partial_period_treatment). Build questions Q1, Q3, Q5, decided under the standing rule on 5 Dec 2026 (not Deepak's
   own picks).

   One row per group root that has an exit event in gold_budget_ownership_exits (method_before full or proportional: the
   budget exit layer posts only for those, so an equity-method associate leaving the group needs no declaration) whose fiscal_year has an approved
   Budget Cycle (epm_staging.budget_cycles holds submitted Cycles only; any scenario, forecast rounds included, Q5 a),
   and where one of these holds. The first exit (lowest year, period, entity) that fails names the row:
     1. budget_exit_treatment is not exactly 'Follow ownership': blank, 'As approved, scope line' (not built), a typo.
     2. It is 'Follow ownership' but the account the exit needs is blank: exit_gain_loss_account for a 'bare' exit,
        disposal_gain_loss_account for a 'disposal' exit.
     3. (Q3) The exit is mid-period (cut_date, the end of the link whose ending caused the exit, is not the last day of
        the exit period, declared_periods(); konsolidat#652 review, finding 1: an exit no link end caused is never
        mid-period) and the root's
        partial_period_treatment is not Whole period, Pro-rate by days or Stub trial balance.
   A root row that is missing reads as blank (join_use_nulls=0 fills the default), so it is flagged by rule 1.

   Fixtures: dbt_project/test_fixtures/assert_budget_exit_treatment_declared.must_flag.sql (flags 5),
   assert_budget_exit_treatment_declared.sql (all declared, passes) and
   assert_budget_exit_treatment_declared.equity_associate.sql (an equity associate exits mid-period, nothing declared,
   passes). #}
with cycle_years as (
    select distinct fiscal_year as fiscal_year
    from {{ source('epm_staging', 'budget_cycles') }}
),

{# the group's root row, any() per column so a duplicated root cannot fan out #}
root as (
    select
        consolidation_group,
        any(budget_exit_treatment) as budget_exit_treatment,
        any(partial_period_treatment) as partial_period_treatment,
        any(exit_gain_loss_account) as exit_gain_loss_account,
        any(disposal_gain_loss_account) as disposal_gain_loss_account
    from {{ source('epm_gold', 'consolidation_groups') }}
    where data_area_id = ''
    group by consolidation_group
),

exits as (
    select
        x.consolidation_group as consolidation_group,
        x.data_area_id as data_area_id,
        x.fiscal_year as fiscal_year,
        x.fiscal_period as fiscal_period,
        x.cut_date as cut_date,
        x.exit_kind as exit_kind,
        dp.end_date as period_end_date
    from {{ ref('gold_budget_ownership_exits') }} as x
    inner join {{ declared_periods() }} as dp
        on dp.fiscal_year = x.fiscal_year and dp.fiscal_period = x.fiscal_period
    where x.fiscal_year in (select fiscal_year from cycle_years)
      and x.method_before in ('full', 'proportional')
),

judged as (
    select
        e.consolidation_group as consolidation_group,
        e.data_area_id as data_area_id,
        e.fiscal_year as fiscal_year,
        e.fiscal_period as fiscal_period,
        e.exit_kind as exit_kind,
        r.budget_exit_treatment as declared_value,
        multiIf(
            r.budget_exit_treatment != 'Follow ownership',
                'budget_exit_treatment is not Follow ownership (blank, a value not built yet, or a typo)',
            e.exit_kind = 'bare' and r.exit_gain_loss_account = '',
                'Follow ownership needs exit_gain_loss_account on the root for a bare exit, and it is blank',
            e.exit_kind = 'disposal' and r.disposal_gain_loss_account = '',
                'Follow ownership needs disposal_gain_loss_account on the root for a disposal exit, and it is blank',
            isNotNull(e.cut_date) and e.cut_date != e.period_end_date
                and r.partial_period_treatment not in ('Whole period', 'Pro-rate by days', 'Stub trial balance'),
                'mid-period exit; partial_period_treatment is not Whole period, Pro-rate by days or Stub trial balance',
            ''
        ) as reason
    from exits as e
    left join root as r on r.consolidation_group = e.consolidation_group
),

{# the first failing exit per root: lowest (year, period, entity) #}
picked as (
    select
        consolidation_group,
        min((fiscal_year, fiscal_period, data_area_id, reason, exit_kind, declared_value)) as pick
    from judged
    where reason != ''
    group by consolidation_group
)

select
    consolidation_group,
    pick.1 as fiscal_year,
    pick.2 as fiscal_period,
    pick.3 as data_area_id,
    pick.5 as exit_kind,
    pick.6 as declared_value,
    concat('group ', consolidation_group, ', FY', toString(pick.1), ', entity ', pick.3, ': ', pick.4) as message
from picked
