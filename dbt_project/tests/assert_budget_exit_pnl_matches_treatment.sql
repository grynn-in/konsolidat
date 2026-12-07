-- konsol#552 step 1, D8 (decided 18 Nov 2026 by Deepak Pai, option C; build question Q3 a taken under the standing
-- rule, 5 Dec 2026, which Deepak may override): under 'Follow ownership' the exit period's P&L of an exiting
-- entity follows the group root's partial_period_treatment, the same as line 105 of the actuals disposal journal
-- (gold_business_disposal_journal, post_disposal_pnl_lines).
-- Severity ERROR (the dbt default): a P&L that keeps the days after the entity left the group is a wrong
-- consolidated figure.
--
-- Scope. Every exit event (G, E, P) of gold_budget_ownership_exits whose method before is 'full' or
-- 'proportional', in a group whose root row (data_area_id = '') declares budget_exit_treatment exactly
-- 'Follow ownership'. keep < 1 only for an end that cut P inside P before P's last day (a mid-period exit; an exit on a
-- period's last day, or one no link end caused, removes no days and keeps the whole of P, so any line 105 it carries
-- flags). The cut is the end of the link whose ending took E out of the group,
-- re-derived from the sources: a link end a successor or a transfer continues, a method change and a lapsed
-- declaration cut nothing (konsolidat#652 review, finding 1). P is the declared Regular period
-- (epm_staging.fiscal_periods) that holds the cut, found from the calendar, not read from the model (re-review,
-- finding 1). Each
-- (scenario, cycle, layer) the budget holds E in at P whose Cycle's fiscal year is P's year is its own consolidation.
--
-- The rule, per P&L account AND dimension slice of E (gold_consolidated_budget_tb.is_pnl = 1, the classification line 105 reads): the amount
-- in P, summed over EVERY layer of
-- gold_fully_consolidated_budget, must equal the entity layer's amount in P (gold_consolidated_budget_tb,
-- group_amount) times keep, within materiality_floor():
--   'Pro-rate by days'   keep = 1 - f, f = partial_period_removed_fraction('disposal', cut, P start, P end)
--                        = the days after the cut / the days of P (the day of the cut stays with the group);
--   'Whole period'       keep = 1 (the disposal journal posts no line 105);
--   'Stub trial balance' keep = 1: there is no budget stub, so a stub is the whole period, BY DECISION (Q3 a). The
--                        disposal journal also posts no line 105 for it (the uploaded period is the stub, unscaled).
-- An undeclared treatment on a mid-period exit is an ERROR of assert_budget_exit_treatment_declared (Q3 a), not here. The root's exit_gain_loss_account
-- and disposal_gain_loss_account are excluded from both sides: they carry the balancing figure, not the entity's P&L.
-- Compared per slice within 0.01, as assert_post_disposal_pnl_carries_its_slices compares (konsolidat#652 review, finding 2):
-- the model floors line 105 at materiality_floor() per slice, so a slice under it posts nothing; summed per account, several
-- such slices could exceed the floor and raise an ERROR that skips the chain downstream. Fixture: .sub_floor_slices.
--
-- Fixtures: the same entity in three groups of treatment. Group ZZXG (USD); root: nci_account ZZ3500,
-- exit_gain_loss_account ZZ4960, disposal_gain_loss_account ZZ4970, budget_exit_treatment 'Follow ownership'.
-- Entity (EUR), full 100% from 2020-01-01, end_date 2026-02-14: P = FY2026 P2 (1-28 Feb, 28 days). Days after
-- end_date: dateDiff('day', 14 Feb, 28 Feb) = 14, so f = 14 / 28 = 0.5. Cycle ZZ-CY-X1, layer base. Rate Set ZZBUD,
-- EUR->USD Closing / Average: P1 1.10 / 1.10, P2 1.20 / 1.15.
-- Budget (EUR): P1 ZZ1000 +500, ZZ4000 -400 (L = +100); P2 ZZ1000 +100, ZZ2000 -50, ZZ4000 -100, ZZ5000 +50.
-- The entity layer's P&L in P2 (USD, average 1.15): ZZ4000 -115.00 | ZZ5000 +57.50.
--   .pro_rate     ZZXP, root 'Pro-rate by days':  expected ZZ4000 -57.50 | ZZ5000 +28.75 (keep 0.5).
--   .whole_period ZZXW, root 'Whole period':       expected ZZ4000 -115.00 | ZZ5000 +57.50.
--   .stub         ZZXS, root 'Stub trial balance': expected ZZ4000 -115.00 | ZZ5000 +57.50 (whole period, by decision).
-- Red before D9 (the model posts no line 105): .pro_rate flags 2 rows (ZZ4000 and ZZ5000, each 57.50 / 28.75 too
-- much); .whole_period and .stub pass already and must keep passing.
-- Lines D9 must post for .pro_rate (ownership_exit layer, P2, USD, dimensions blank), the budget twin of line 105:
--   line 105  ZZ4000 +57.50 (= -(-115.00 x 0.5)) | ZZ5000 -28.75 (= -(57.50 x 0.5)), one per account and slice;
--   line 199  ZZ4960 +468.75: the balancing line is minus the sum of the others. Line 0 ZZ1000 -720 | ZZ2000 +60 |
--   UNBALANCED +110 | CTA +52.50 sums -497.50 and the 105 lines +28.75, so 199 = +468.75 (not the +497.50 of a
--   whole-period exit).
with policy as (
    select consolidation_group,
        any(budget_exit_treatment) as budget_exit_treatment,
        any(partial_period_treatment) as partial_period_treatment,
        any(exit_gain_loss_account) as exit_account,
        any(disposal_gain_loss_account) as disposal_account
    from {{ source('epm_gold', 'consolidation_groups') }}
    where data_area_id = ''
    group by consolidation_group
),

{# every exit under Follow ownership is judged, cut or not (konsolidat#652 review, finding 1): an exit with no cut keeps
   the whole of P, so a line 105 the model posts for it flags. An exit with a cut is judged in the Regular period that
   holds the cut, found from the calendar (re-review, finding 1; macros/exit_cause_ends.sql), not in the model's P, so
   a model that posts the exit in another period flags. keep is what is left of that period's P&L; join_use_nulls=0, so
   an exit with no cut reads has_cut = 0 and is judged in the model's P #}
exits as (
    select x.consolidation_group as consolidation_group, x.data_area_id as data_area_id,
        if(c.has_cut = 1, c.cut_year, toUInt16(x.fiscal_year)) as exit_year,
        if(c.has_cut = 1, c.cut_period, toUInt16(x.fiscal_period)) as exit_period,
        p.partial_period_treatment as treatment, p.exit_account as exit_account, p.disposal_account as disposal_account,
        if(p.partial_period_treatment = 'Pro-rate by days' and c.has_cut = 1,
           1 - {{ partial_period_removed_fraction('disposal', 'c.cut_on', 'c.span_start', 'c.span_end') }},
           toFloat64(1)) as keep
    from {{ ref('gold_budget_ownership_exits') }} as x
    inner join policy as p
        on p.consolidation_group = x.consolidation_group
    {# include_retained_steps=true and include_disposals=true, as gold_budget_ownership_exits (konsol#660 B1, tasks T1
       and T2: E's own disposal cuts its budget exit, and so does an ancestor's retained-equity disposal) #}
    left join {{ exit_cuts_from_sources(ref('gold_budget_ownership_exits'), include_retained_steps=true,
                                        include_disposals=true) }} as c
        on c.g = x.consolidation_group and c.e = x.data_area_id
        and c.out_year = toUInt16(x.out_fiscal_year) and c.out_period = toUInt16(x.out_fiscal_period)
    where p.budget_exit_treatment = 'Follow ownership'
      and x.method_before in ('full', 'proportional')
),

{# the consolidations the budget holds E in at P, with the Cycle's fiscal year = P's year #}
scope as (
    select distinct x.consolidation_group as consolidation_group, x.data_area_id as data_area_id,
        x.exit_year as exit_year, x.exit_period as exit_period,
        b.scenario_id as scenario_id, b.cycle as cycle, b.layer as layer,
        x.treatment as treatment, x.exit_account as exit_account, x.disposal_account as disposal_account, x.keep as keep
    from exits as x
    inner join {{ ref('gold_consolidated_budget_tb') }} as b
        on b.consolidation_group = x.consolidation_group and b.data_area_id = x.data_area_id
        and toUInt16(b.fiscal_year) = x.exit_year and toUInt16(b.fiscal_period) = x.exit_period
    inner join {{ source('epm_staging', 'budget_cycles') }} as bc
        on bc.name = b.cycle and toUInt16(bc.fiscal_year) = x.exit_year
),

{# P&L is gold_consolidated_budget_tb.is_pnl on both sides, the classification line 105 reads (konsolidat#652 review,
   finding 3) #}
pnl_accounts as (
    select distinct main_account
    from {{ ref('gold_consolidated_budget_tb') }}
    where is_pnl = 1
),

{# what the treatment says: the entity layer's P&L in P x keep #}
expected as (
    select s.consolidation_group as consolidation_group, s.data_area_id as data_area_id,
        s.exit_year as exit_year, s.exit_period as exit_period, s.scenario_id as scenario_id, s.cycle as cycle,
        s.layer as layer, s.treatment as treatment, b.main_account as main_account,
        {{ dim_select(prefix='b.', dims=get_budget_dimensions(), trailing=true) }}
        sum(toFloat64(b.group_amount)) * any(s.keep) as expected_amount, toFloat64(0) as actual_amount
    from scope as s
    inner join {{ ref('gold_consolidated_budget_tb') }} as b
        on b.consolidation_group = s.consolidation_group and b.data_area_id = s.data_area_id
        and toUInt16(b.fiscal_year) = s.exit_year and toUInt16(b.fiscal_period) = s.exit_period
        and b.scenario_id = s.scenario_id and b.cycle = s.cycle and b.layer = s.layer
    where b.is_pnl = 1 and b.main_account != s.exit_account and b.main_account != s.disposal_account
    group by s.consolidation_group, s.data_area_id, s.exit_year, s.exit_period, s.scenario_id, s.cycle, s.layer,
        s.treatment, b.main_account
        {{ dim_group_by(prefix='b.', dims=get_budget_dimensions(), leading=true) }}
),

{# what the FCB holds: every layer, E's P&L accounts, P #}
actual as (
    select s.consolidation_group as consolidation_group, s.data_area_id as data_area_id,
        s.exit_year as exit_year, s.exit_period as exit_period, s.scenario_id as scenario_id, s.cycle as cycle,
        s.layer as layer, s.treatment as treatment, f.main_account as main_account,
        {{ dim_select(prefix='f.', dims=get_budget_dimensions(), trailing=true) }}
        toFloat64(0) as expected_amount, sum(toFloat64(f.amount)) as actual_amount
    from scope as s
    inner join {{ ref('gold_fully_consolidated_budget') }} as f
        on f.consolidation_group = s.consolidation_group and f.data_area_id = s.data_area_id
        and toUInt16(f.fiscal_year) = s.exit_year and toUInt16(f.fiscal_period) = s.exit_period
        and f.scenario_id = s.scenario_id and f.cycle = s.cycle and f.layer = s.layer
    where f.main_account in (select main_account from pnl_accounts)
      and f.main_account != s.exit_account and f.main_account != s.disposal_account
    group by s.consolidation_group, s.data_area_id, s.exit_year, s.exit_period, s.scenario_id, s.cycle, s.layer,
        s.treatment, f.main_account
        {{ dim_group_by(prefix='f.', dims=get_budget_dimensions(), leading=true) }}
),

both_sides as (
    select * from expected
    union all
    select * from actual
)

select 'exit-period P&L does not follow the treatment' as check_name,
    consolidation_group, data_area_id as exited_entity, exit_year, exit_period, scenario_id, cycle, layer,
    treatment, main_account,
    {{ dim_select(dims=get_budget_dimensions(), trailing=true) }}
    sum(expected_amount) as expected_total, sum(actual_amount) as actual_total
from both_sides
group by consolidation_group, data_area_id, exit_year, exit_period, scenario_id, cycle, layer, treatment, main_account
         {{ dim_group_by(dims=get_budget_dimensions(), leading=true) }}
having abs(actual_total - expected_total) > 0.01
{%- if var('fixture_tests', false) %}

union all

{# konsolidat#310 K2.4 re-review, finding 1; konsol#660 B1, task T2 (compiled only under var fixture_tests): the budget
   takes a descendant's step to equity under an ancestor's retained 'equity' stake as an exit (include_retained_steps=true),
   so the ancestor's Business Disposal date is the cut. Fixture .retained_equity_ancestor: ZZKE sold on 2026-02-15
   keeping 30% at 'equity', its descendant ZZKD's own link ends on 2026-02-20; ZZKD's ZZ4000 in P2 keeps 15 of 28 days
   (the 15 Feb cut, not its own 20 Feb end): -100 EUR x 1.15 x 15/28 = -61.607143. A literal, so a model and
   exit_cuts_from_sources() that agree on the wrong cut still flag. #}
select 'exit-period P&L differs from the hand figure' as check_name,
    consolidation_group, data_area_id as exited_entity, exit_year, exit_period, '' as scenario_id, '' as cycle,
    '' as layer, 'Pro-rate by days' as treatment, main_account,
    {{ dim_empty_strings(dims=get_budget_dimensions(), trailing=true) }}
    sum(hand_amount) as expected_total, sum(fcb_amount) as actual_total
from (
    select * from (
        select 'ZZKG' as consolidation_group, 'ZZKD' as data_area_id, toUInt16(2026) as exit_year,
            toUInt16(2) as exit_period, 'ZZ4000' as main_account, toFloat64(-100.0 * 1.15 * 15 / 28) as hand_amount,
            toFloat64(0) as fcb_amount
    )
    where 'ZZKE' in (select disposed_entity from {{ source('epm_staging', 'business_disposals') }})

    union all

    select consolidation_group, data_area_id, toUInt16(fiscal_year), toUInt16(fiscal_period), main_account,
        toFloat64(0), toFloat64(amount)
    from {{ ref('gold_fully_consolidated_budget') }}
    where consolidation_group = 'ZZKG' and data_area_id = 'ZZKD' and main_account = 'ZZ4000'
      and toUInt16(fiscal_year) = 2026 and toUInt16(fiscal_period) = 2
      and 'ZZKE' in (select disposed_entity from {{ source('epm_staging', 'business_disposals') }})
)
group by consolidation_group, data_area_id, exit_year, exit_period, main_account
having abs(actual_total - expected_total) > 0.01

union all

{# konsol#660 B1, task T1 (compiled only under var fixture_tests): a Business Disposal of E that keeps a stake is a budget
   exit of E, cut on its disposal date (E's own end is the cause, though the stake's successor continues the link).
   Fixtures .retained_equity_own (ZZYA, stake kept at 'equity') and .retained_none_own (ZZYN, at 'none'): E held 100%
   'full' in ZZYG, sold on 2026-03-15 keeping 30%; root 'Pro-rate by days'. E's ZZ4000 in P3 keeps 15 of 31 days:
   -100 x 15/31 = -48.387097. And gold_budget_ownership_exits holds exactly one row for E: P3, cut 2026-03-15,
   exit_kind 'disposal' (main_account carries the row's key; 1 per row on each side). Each hand row is keyed on E's
   disposal. Literals, so a model and exit_cuts_from_sources() that agree on the wrong cut still flag. #}
select 'exit-period P&L differs from the hand figure' as check_name,
    consolidation_group, data_area_id as exited_entity, exit_year, exit_period, '' as scenario_id, '' as cycle,
    '' as layer, 'Pro-rate by days' as treatment, main_account,
    {{ dim_empty_strings(dims=get_budget_dimensions(), trailing=true) }}
    sum(hand_amount) as expected_total, sum(fcb_amount) as actual_total
from (
    select * from (
        select 'ZZYG' as consolidation_group, arrayJoin(['ZZYA', 'ZZYN']) as data_area_id, toUInt16(2026) as exit_year,
            toUInt16(3) as exit_period, 'ZZ4000' as main_account, toFloat64(-100.0 * 15 / 31) as hand_amount,
            toFloat64(0) as fcb_amount
    )
    where data_area_id in (select disposed_entity from {{ source('epm_staging', 'business_disposals') }})

    union all

    select consolidation_group, data_area_id, toUInt16(fiscal_year), toUInt16(fiscal_period), main_account,
        toFloat64(0), toFloat64(amount)
    from {{ ref('gold_fully_consolidated_budget') }}
    where consolidation_group = 'ZZYG' and data_area_id in ('ZZYA', 'ZZYN') and main_account = 'ZZ4000'
      and toUInt16(fiscal_year) = 2026 and toUInt16(fiscal_period) = 3
      and data_area_id in (select disposed_entity from {{ source('epm_staging', 'business_disposals') }})
)
group by consolidation_group, data_area_id, exit_year, exit_period, main_account
having abs(actual_total - expected_total) > 0.01

union all

select 'budget exit event differs from the hand row' as check_name,
    'ZZYG' as consolidation_group, data_area_id as exited_entity, toUInt16(0) as exit_year, toUInt16(0) as exit_period,
    '' as scenario_id, '' as cycle, '' as layer, 'Pro-rate by days' as treatment, event_key as main_account,
    {{ dim_empty_strings(dims=get_budget_dimensions(), trailing=true) }}
    sum(hand_rows) as expected_total, sum(model_rows) as actual_total
from (
    select * from (
        select arrayJoin(['ZZYA', 'ZZYN']) as data_area_id, 'P2026/3 cut 2026-03-15 disposal' as event_key,
            toFloat64(1) as hand_rows, toFloat64(0) as model_rows
    )
    where data_area_id in (select disposed_entity from {{ source('epm_staging', 'business_disposals') }})

    union all

    select data_area_id,
        concat('P', toString(fiscal_year), '/', toString(fiscal_period), ' cut ',
            if(cut_date is null, 'none', toString(assumeNotNull(cut_date))), ' ', exit_kind),
        toFloat64(0), toFloat64(1)
    from {{ ref('gold_budget_ownership_exits') }}
    where consolidation_group = 'ZZYG' and data_area_id in ('ZZYA', 'ZZYN')
)
group by data_area_id, event_key
having abs(actual_total - expected_total) > 0.01
{%- endif %}
