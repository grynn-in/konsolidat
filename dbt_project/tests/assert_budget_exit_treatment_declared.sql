{# konsol#552 step 1. Decision: Deepak Pai, 18 Nov 2026 C (budget_exit_treatment declared per group, no default; a build
   with an exit inside an approved Cycle's year and no declaration on the root is an ERROR, the pattern of
   partial_period_treatment). Build questions Q1, Q3, Q5, decided under the standing rule on 5 Dec 2026 (not Deepak's
   own picks).

   One row per group root that has an exit event in gold_budget_ownership_exits (method_before full or proportional, or an
   'equity' exit judged below) whose fiscal_year has an approved
   Budget Cycle (epm_staging.budget_cycles holds submitted Cycles only; any scenario, forecast rounds included, Q5 a),
   and where one of these holds. The first exit (lowest year, period, entity) that fails names the row:
     1. budget_exit_treatment is not exactly 'Follow ownership': blank, 'As approved, scope line' (not built), a typo.
     2. It is 'Follow ownership' but the account the exit needs is blank: exit_gain_loss_account for a 'bare' exit,
        disposal_gain_loss_account for a 'disposal' exit.
     3. (Q3) The exit is mid-period (cut_date, the end of the link whose ending caused the exit, falls on or after the
        exit period's start and before its last day, P's Regular span in epm_staging.fiscal_periods: the span the
        budget line 105, the actuals journal and the actuals ERROR cut on; konsolidat#652 review, findings 1 and 5:
        an exit no link end caused is never mid-period, nor is one whose cut falls before P) and the root's
        partial_period_treatment is not Whole period, Pro-rate by days or Stub trial balance.
     4. (konsol#660 B1, task T4; standing rule, not the product owner's pick) A 'disposal' exit whose Business Disposal
        kept a stake that cannot post line 106 in some approved Cycle (budget_retained_stakes(), macros/budget_rates.sql,
        the definition gold_fully_consolidated_budget reads): the root's retained_interest_account is blank, or the
        stake's currency has no single usable Closing rate in that Cycle's Rate Set for the exit period. The exit then
        posts nothing in that Cycle (no fallback), so the build stops here.
   Also judged, an exit with method_before 'equity' when the budget reverses something there (rule 3 does not apply: the
   budget cuts no equity P&L):
     (T5) the entity's stake was kept at 'equity' by an earlier Business Disposal in that fiscal year; the budget
          reverses the stake's line 106 against the account of the exit's kind (rule 2; rules 1 and 4 hold already for
          the disposal);
     (konsol#660 B2 review, finding 1) the budget would reverse EQ_INVEST at the exit: gold_budget_equity_method has
          EQ_INVEST in a Cycle of the exit's fiscal year, in the periods after the previous exit of (G, E) up to the
          exit's, summing above materiality_floor() per scenario, Cycle and layer (the window and floor of
          gold_fully_consolidated_budget's exit_equity_invest_lines). It reverses that only under 'Follow ownership'
          with the exit kind's account, so an undeclared exit would leave EQ_INVEST on the balance sheet. An associate
          held at equity from the start is judged this way too; an exit with nothing to reverse (no pick-up, EQ_INVEST
          only before the previous exit, in another Cycle year or after the exit) needs no declaration.
   A root row that is missing reads as blank (join_use_nulls=0 fills the default), so it is flagged by rule 1.

   Fixtures: dbt_project/test_fixtures/assert_budget_exit_treatment_declared.must_flag.sql (flags 5),
   assert_budget_exit_treatment_declared.sql (all declared, passes) and
   .equity_associate.must_flag.sql (flags 2: associates with EQ_INVEST exit, nothing declared or the exit account
   blank), .equity_associate_no_pickup.sql (an equity associate with no EQ_INVEST exits, nothing declared, passes),
   .second_equity_exit_no_invest.sql (EQ_INVEST only before the first of two exits; the second's account blank, passes),
   .equity_invest_other_cycle_year.sql and .equity_invest_after_exit.sql (nothing to reverse, nothing declared, pass),
   .transfer_then_lapse.sql (no link end caused the exit, passes) and .end_before_exit_period.sql (the cut
   falls before the exit period, passes); .retained_account_blank.must_flag.sql and .retained_unrated.must_flag.sql
   (rule 4, flag 1 each). #}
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

{# P's declared span: the Regular period of the calendar, the span gold_fully_consolidated_budget's line 105 and the
   actuals journal cut on #}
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

{# konsol#660 B1 T4: the stakes that cannot post, one reason per (G, E, period): a blank account first #}
blocked_stakes as (
    select
        consolidation_group,
        data_area_id,
        stake_year,
        stake_period,
        argMin(block_reason, (block_rank, cycle)) as stake_reason
    from {{ budget_retained_stakes() }}
    where block_rank > 0
    group by consolidation_group, data_area_id, stake_year, stake_period
),

{# konsol#660 B1 T5: the disposals that kept a stake at 'equity', as ords, for the later exit of the stake #}
equity_stake_ords as (
    select consolidation_group, data_area_id, stake_year, min(toUInt32(stake_year) * 1000 + stake_period) as first_stake_ord
    from {{ budget_retained_stakes() }}
    where retained_method = 'equity'
    group by consolidation_group, data_area_id, stake_year
),

{# konsol#660 B2 review, finding 1: the 'equity' exits that gold_fully_consolidated_budget would reverse EQ_INVEST at,
   with its own expressions (budget_stake_exit_candidates, budget_cycle_years, exit_equity_invest_lines): the EQ_INVEST
   of a Cycle of the exit's fiscal year in the periods after the previous exit of (G, E) (previous_ord, 0 = none) up
   to the exit's, summed per scenario, Cycle and layer, above materiality_floor(). The model also skips a disposal exit
   blocked in that Cycle (budget_blocked_exits); this test still judges it, so rule 4 names the block. #}
exit_windows as (
    select
        consolidation_group,
        data_area_id,
        toUInt16(fiscal_year) as exit_year,
        toUInt16(fiscal_period) as exit_period,
        method_before,
        lagInFrame(toUInt32(fiscal_year) * 1000 + fiscal_period, 1, toUInt32(0)) over (
            partition by consolidation_group, data_area_id
            order by fiscal_year, fiscal_period
            rows between unbounded preceding and current row
        ) as previous_ord
    from {{ ref('gold_budget_ownership_exits') }}
),

budget_cycle_years as (
    select name as cycle_name, any(toUInt16(fiscal_year)) as cycle_year
    from {{ source('epm_staging', 'budget_cycles') }}
    group by name
),

equity_invest_exits as (
    select distinct consolidation_group, data_area_id, exit_year, exit_period, toUInt8(1) as has_invest
    from (
        select
            e.consolidation_group as consolidation_group,
            e.data_area_id as data_area_id,
            e.exit_year as exit_year,
            e.exit_period as exit_period,
            q.scenario_id as scenario_id,
            q.cycle as cycle,
            q.layer as layer,
            -sum(toFloat64(q.amount)) as line_amount
        from exit_windows as e
        inner join {{ ref('gold_budget_equity_method') }} as q
            on q.consolidation_group = e.consolidation_group
            and q.data_area_id = e.data_area_id
        inner join budget_cycle_years as cy
            on cy.cycle_name = q.cycle
        where e.method_before = 'equity'
          and q.main_account = 'EQ_INVEST'
          and cy.cycle_year = e.exit_year
          and (toUInt16(q.fiscal_year), toUInt16(q.fiscal_period)) <= (e.exit_year, e.exit_period)
          and toUInt32(q.fiscal_year) * 1000 + q.fiscal_period > e.previous_ord
        group by e.consolidation_group, e.data_area_id, e.exit_year, e.exit_period, q.scenario_id, q.cycle, q.layer
        having abs(line_amount) > {{ materiality_floor() }}
    )
),

exits as (
    select
        x.consolidation_group as consolidation_group,
        x.data_area_id as data_area_id,
        x.fiscal_year as fiscal_year,
        x.fiscal_period as fiscal_period,
        x.cut_date as cut_date,
        x.exit_kind as exit_kind,
        x.method_before as method_before,
        {# join_use_nulls=0: no blocked stake reads '' #}
        bs.stake_reason as stake_reason,
        {# join_use_nulls=0: an exit period with no Regular span reads 1970-01-01 twice, so nothing is mid-period #}
        sp.span_start as span_start,
        sp.span_end as span_end
    from {{ ref('gold_budget_ownership_exits') }} as x
    left join exit_spans as sp
        on sp.span_year = toUInt16(x.fiscal_year) and sp.span_period = toUInt16(x.fiscal_period)
    left join blocked_stakes as bs
        on bs.consolidation_group = x.consolidation_group
        and bs.data_area_id = x.data_area_id
        and bs.stake_year = toUInt16(x.fiscal_year)
        and bs.stake_period = toUInt16(x.fiscal_period)
    {# join_use_nulls=0: no stake kept at 'equity' that year reads 0 #}
    left join equity_stake_ords as es
        on es.consolidation_group = x.consolidation_group
        and es.data_area_id = x.data_area_id
        and es.stake_year = toUInt16(x.fiscal_year)
    {# join_use_nulls=0: no EQ_INVEST to reverse at this exit reads 0 #}
    left join equity_invest_exits as ei
        on ei.consolidation_group = x.consolidation_group
        and ei.data_area_id = x.data_area_id
        and ei.exit_year = toUInt16(x.fiscal_year)
        and ei.exit_period = toUInt16(x.fiscal_period)
    where x.fiscal_year in (select fiscal_year from cycle_years)
      and (x.method_before in ('full', 'proportional')
           or (x.method_before = 'equity'
               and es.first_stake_ord > 0
               and es.first_stake_ord < toUInt32(x.fiscal_year) * 1000 + x.fiscal_period)
           or (x.method_before = 'equity' and ei.has_invest = 1))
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
            e.exit_kind = 'disposal' and e.stake_reason != '',
                e.stake_reason,
            e.method_before != 'equity'
                and isNotNull(e.cut_date) and e.cut_date >= e.span_start and e.cut_date < e.span_end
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
