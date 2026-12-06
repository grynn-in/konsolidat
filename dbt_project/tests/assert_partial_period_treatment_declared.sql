{# konsolidat#171 step 2c. Decisions: Deepak Pai, 18 Sep 2026 (mid-period P&L follows the group root's declared
   partial_period_treatment: Whole period | Pro-rate by days | Stub trial balance; no default, required once a
   business combination exists) and 10 Nov 2026 Q1 A (an undeclared treatment with a mid-period deal is a build
   ERROR naming the group and the deal, never a silent default).

   One row per submitted business combination, or business disposal (a stake kept or not), that falls
   mid-period and whose group root row (epm_gold.consolidation_groups, data_area_id = '') does not carry one
   of the three exact values: blank, no root row, or a typo such as 'Pro rata'. The deal period is the Regular
   period deal_period_holds() gives (lowest tuple, as both deal journals pick it). Mid-period: an acquisition
   dated after the period's start_date; a full disposal dated before the period's end_date. A deal on the first
   day (acquisition) or last day (disposal) is a whole-period deal and needs no treatment. konsolidat#310 K2.3: a
   disposal that keeps a stake posts its journal, line 105 included, so it needs a treatment as a full one does
   (before K2.3 it was out of scope; .must_flag BD ZZV). A date no Regular period holds is not judged here:
   assert_acquisition_accounts_declared already names it.

   konsolidat#652 follow-up: the same rule for a bare link end. One more row per ownership exit (gold_ownership_exits,
   ref()d so dbt orders it; method_before full or proportional, as gold_ownership_exit_journal line 106) whose cut_date
   (the end of the link whose ending caused the exit; konsolidat#652 review, finding 1: a link end a transfer continues,
   followed by a method lapse, is no cut) falls inside its exit period P before P's last day (the journal's own test:
   cut_date >= P start and < P end, P the
   Regular period of epm_staging.fiscal_periods) and whose root does not carry one of the three values. Without it the
   journal posts no line 106 and the exit reads as 'Whole period' by silence. deal is the exited entity, deal_type
   'Ownership Period end', deal_date the cut_date; an exit on P's last day is a whole-period exit and needs none.

   Fixtures: dbt_project/test_fixtures/assert_partial_period_treatment_declared.must_flag.sql (flags 3),
   assert_partial_period_treatment_declared.sql (all three declared, passes),
   assert_partial_period_treatment_declared.bare_exit_mid_period.must_flag.sql (flags 1) and
   assert_partial_period_treatment_declared.bare_exit_last_day.sql (blank treatment, exit on the last day, passes) and
   assert_partial_period_treatment_declared.transfer_then_lapse.sql (blank treatment, no link end caused the exit,
   passes). #}
with held as (
    select
        bc.consolidation_group as consolidation_group,
        bc.name as deal,
        'Business Combination' as deal_type,
        bc.acquisition_date as deal_date,
        fp.fiscal_year as fiscal_year,
        fp.fiscal_period as fiscal_period,
        fp.start_date as start_date,
        fp.end_date as end_date
    from {{ source('epm_staging', 'business_combinations') }} as bc
    cross join {{ source('epm_staging', 'fiscal_periods') }} as fp
    where {{ deal_period_holds('fp', 'bc.acquisition_date') }}

    union all

    select
        bd.consolidation_group as consolidation_group,
        bd.name as deal,
        'Business Disposal' as deal_type,
        bd.disposal_date as deal_date,
        fp.fiscal_year as fiscal_year,
        fp.fiscal_period as fiscal_period,
        fp.start_date as start_date,
        fp.end_date as end_date
    from {{ source('epm_staging', 'business_disposals') }} as bd
    cross join {{ source('epm_staging', 'fiscal_periods') }} as fp
    where {{ deal_period_holds('fp', 'bd.disposal_date') }}
),

{# the bare link ends that cut P's P&L when the treatment is declared: mid-period exits of full or proportional entities #}
exit_spans as (
    select
        toUInt16(fiscal_year) as span_year,
        toUInt16(fiscal_period) as span_period,
        min(start_date) as span_start,
        max(end_date) as span_end
    from {{ source('epm_staging', 'fiscal_periods') }}
    where period_type = 'Regular'
    group by span_year, span_period
),

mid_period_exits as (
    select
        x.consolidation_group as consolidation_group,
        x.data_area_id as deal,
        'Ownership Period end' as deal_type,
        assumeNotNull(x.cut_date) as deal_date,
        toUInt16(x.fiscal_year) as fiscal_year,
        toUInt16(x.fiscal_period) as fiscal_period,
        sp.span_start as start_date,
        sp.span_end as end_date
    from {{ ref('gold_ownership_exits') }} as x
    inner join exit_spans as sp
        on sp.span_year = toUInt16(x.fiscal_year)
        and sp.span_period = toUInt16(x.fiscal_period)
    where x.method_before in ('full', 'proportional')
      and x.cut_date >= sp.span_start
      and x.cut_date < sp.span_end
),

{# the first (lowest) Regular period per deal, as the journals take it; mid-period is judged against it #}
deal_span as (
    select
        consolidation_group,
        deal,
        any(deal_type) as deal_type,
        any(deal_date) as deal_date,
        min((fiscal_year, fiscal_period, start_date, end_date)) as pick
    from held
    group by consolidation_group, deal
),

{# the group's root row, any() per column so a duplicated root cannot fan out (as the disposal journal) #}
root as (
    select
        consolidation_group,
        any(partial_period_treatment) as declared_value
    from {{ source('epm_gold', 'consolidation_groups') }}
    where data_area_id = ''
    group by consolidation_group
)

select
    s.consolidation_group as consolidation_group,
    s.deal as deal,
    s.deal_type as deal_type,
    s.deal_date as deal_date,
    s.pick.1 as fiscal_year,
    s.pick.2 as fiscal_period,
    s.pick.3 as start_date,
    s.pick.4 as end_date,
    r.declared_value as declared_value,
    concat(if(s.deal_type = 'Business Combination',
              'acquisition after the first day of the period',
              'disposal before the last day of the period'), '; partial_period_treatment is not Whole period, Pro-rate by days or Stub trial balance') as reason
from deal_span as s
left join root as r on r.consolidation_group = s.consolidation_group
where ((s.deal_type = 'Business Combination' and s.deal_date > s.pick.3)
        or (s.deal_type = 'Business Disposal' and s.deal_date < s.pick.4))
  and r.declared_value not in ('Whole period', 'Pro-rate by days', 'Stub trial balance')

union all

select
    e.consolidation_group as consolidation_group,
    e.deal as deal,
    e.deal_type as deal_type,
    e.deal_date as deal_date,
    e.fiscal_year as fiscal_year,
    e.fiscal_period as fiscal_period,
    e.start_date as start_date,
    e.end_date as end_date,
    r.declared_value as declared_value,
    'bare link end mid-period; partial_period_treatment is not declared (Whole period, Pro-rate by days or Stub trial balance)' as reason
from mid_period_exits as e
left join root as r on r.consolidation_group = e.consolidation_group
where r.declared_value not in ('Whole period', 'Pro-rate by days', 'Stub trial balance')
