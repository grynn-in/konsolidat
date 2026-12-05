-- konsol#552 step 1 (decided 18 Nov 2026 by Deepak Pai, option C; build questions Q2 b and Q4 a taken under the
-- standing rule, 5 Dec 2026): under 'Follow ownership' the consolidated budget derecognises an exiting entity.
-- The actuals twin is assert_exit_derecognises_carried (konsolidat#335, X3); this test mirrors it on
-- gold_fully_consolidated_budget (FCB).
-- Severity ERROR (the dbt default): a budget balance sheet that still holds an entity after it left the group is a
-- wrong consolidated figure, not a warning.
--
-- Scope. Every exit event (G, E, P) of gold_budget_ownership_exits (bare and disposal alike, D2) whose method before
-- the exit is 'full' or 'proportional', in a group whose root row (data_area_id = '') declares
-- budget_exit_treatment exactly 'Follow ownership'. The exit account is not part of the scope: a group that follows
-- ownership and declares no exit_gain_loss_account (or disposal_gain_loss_account for a 'disposal' exit) leaves
-- E's balances carried, and that is flagged here too.
--
-- The rule, per consolidation of its own (scenario_id, cycle, layer): for the check period Q = A, the anchor, and
-- each later declared period of the Cycle's fiscal year, the cumulative amount to Q, summed over EVERY layer of the
-- FCB (adjustment_type entity, unbalanced, cta, nci_attribution and ownership_exit) for data_area_id E, must be 0
-- (within the group's materiality floor, materiality_floor(consolidation_group), konsolidat#209 option B) on each of
-- E's carried accounts:
--   - every non-equity balance-sheet account of E in gold_consolidated_budget_tb (is_balance_sheet = 1; equity is
--     the chart's silver_main_accounts.is_equity, as in the actuals test);
--   - 'CTA' (the cta layer and the nci_attribution CTA leg), 'UNBALANCED' (the budget's own local imbalance, Q4 a)
--     and the root's nci_account (the nci_attribution NCI line).
-- Not checked, by design (IFRS 10.B98, as the actuals): the retained-earnings leg of nci_attribution and the P&L.
-- A, the anchor, is the Regular period whose declared span holds the exit's end_date (lowest tuple), read from the
-- calendar, as the actuals test reads it; with no end_date or no holding period, A is the event's period P. An exit
-- is checked against a Cycle only when A falls in the Cycle's fiscal year (budget_cycles.fiscal_year): an exit in
-- another year moves nothing in that Cycle. Check periods stop at a re-entry (Q8 a, out of step 1): from the first
-- later period in which gold_budget_entity_ownership holds E live in G again.
-- Second check: the ownership_exit layer sums to 0 per (group, entity, period, scenario, cycle, layer).
--
-- Fixtures and the lines D6 must post (FCB adjustment_type 'ownership_exit', in P, group currency USD, dimensions
-- blank, per scenario/cycle/layer; line 0 per account, 103 'CTA', 104 nci_account, 'UNBALANCED', 199 exit account).
-- Group ZZXG (USD); root: nci_account ZZ3500, exit_gain_loss_account ZZ4960, disposal_gain_loss_account ZZ4970,
-- partial_period_treatment 'Whole period', budget_exit_treatment 'Follow ownership'. Rate Set ZZBUD, EUR->USD
-- Closing / Average: P1 1.10 / 1.10, P2 1.20 / 1.15, P3 1.25 / 1.22, P4..P6 1.30 / 1.30. Each end_date is a
-- period's last day, so no partial period arises.
--
-- .full_70pct: ZZXE (EUR), full 70%, end 2026-03-31, exit P = FY2026 P3. Cycle ZZ-CY-X1, layer base.
--   Budget (EUR): P1 ZZ1000 +1000, ZZ4000 -1000; P2 ZZ1000 +300, ZZ2000 -100, ZZ4000 -500, ZZ5000 +200 (L = -100);
--   P3 ZZ1000 +100, ZZ4000 -200, ZZ5000 +100; P4 ZZ1000 +50, ZZ4000 -50 (after the exit: dropped by ownership).
--   Carried through P3 (USD): ZZ1000 1,750 (1,400 x 1.25) | ZZ2000 -125 (-100 x 1.25) |
--   UNBALANCED +120 (P2: -(-100 x 1.20)) | CTA -124.60 (cta P2 -115, P3 -63; nci CTA leg P2 +34.50, P3 +18.90) |
--   ZZ3500 -523.50 (nci P1 -330, P2 -138, P3 -55.50).
--   Expected ownership_exit lines in P3: ZZ1000 -1,750 | ZZ2000 +125 | UNBALANCED -120 | CTA +124.60 |
--   ZZ3500 +523.50 | ZZ4960 +1,096.90 (sum 0; = 1,567 net P&L less the minority's 470.10, so E's rows total 0).
--   Red: 5 accounts x 4 check periods (P3..P6) = 20 rows.
-- .proportional: ZZXJ (EUR), proportional 60%, end 2026-02-28, exit P = FY2026 P2. Cycle ZZ-CY-X1, layer base.
--   Budget (EUR): P1 ZZ1000 +500, ZZ4000 -400 (L = +100); P2 ZZ1000 +100, ZZ2000 -50, ZZ4000 -100, ZZ5000 +50.
--   Carried through P2 (USD, at the 60% share): ZZ1000 432 (600 x 1.20 x 0.6) | ZZ2000 -36 |
--   UNBALANCED -66 (P1: -(100 x 1.10 x 0.6)) | CTA -31.50 (P2). No nci_attribution (not full).
--   Expected ownership_exit lines in P2: ZZ1000 -432 | ZZ2000 +36 | UNBALANCED +66 | CTA +31.50 | ZZ4960 +298.50.
--   Red: 4 accounts x 5 check periods (P2..P6) = 20 rows.
-- .two_layers: ZZXT (EUR), full 100%, end 2026-02-28, exit P = FY2026 P2. Cycle ZZ-CY-X1, layers base and challenge,
--   each derecognised on its own (a reversal summed across layers leaves one over- and one under-reversed).
--   base (EUR): P1 ZZ1000 +200, ZZ4000 -200; P2 ZZ1000 +100, ZZ4000 -100.
--     Carried through P2: ZZ1000 360 | CTA -25. Lines: ZZ1000 -360 | CTA +25 | ZZ4960 +335.
--   challenge (EUR): P1 ZZ1000 +50, ZZ4000 -50; P2 ZZ1000 +10, ZZ4000 -10.
--     Carried through P2: ZZ1000 72 | CTA -5.50. Lines: ZZ1000 -72 | CTA +5.50 | ZZ4960 +66.50.
--   UNBALANCED is 0 in both (L = 0): no line. Red: 2 accounts x 5 check periods x 2 layers = 20 rows.
with policy as (
    select consolidation_group, any(budget_exit_treatment) as budget_exit_treatment, any(nci_account) as nci_account
    from {{ source('epm_gold', 'consolidation_groups') }}
    where data_area_id = ''
    group by consolidation_group
),

exits as (
    select x.consolidation_group as consolidation_group, x.data_area_id as data_area_id,
        toUInt16(x.fiscal_year) as fiscal_year, toUInt16(x.fiscal_period) as fiscal_period, x.end_date as end_date
    from {{ ref('gold_budget_ownership_exits') }} as x
    inner join policy as p
        on p.consolidation_group = x.consolidation_group
    where p.budget_exit_treatment = 'Follow ownership'
      and x.method_before in ('full', 'proportional')
),

{# the Regular period holding end_date, read from the calendar (header: A) #}
holding as (
    select x.consolidation_group as consolidation_group, x.data_area_id as data_area_id,
        x.fiscal_year as fiscal_year, x.fiscal_period as fiscal_period,
        count() as n_holding,
        argMin(toUInt16(fp.fiscal_year), (toUInt16(fp.fiscal_year), toUInt16(fp.fiscal_period))) as holding_year,
        argMin(toUInt16(fp.fiscal_period), (toUInt16(fp.fiscal_year), toUInt16(fp.fiscal_period))) as holding_period
    from exits as x
    cross join {{ source('epm_staging', 'fiscal_periods') }} as fp
    where x.end_date is not null
      and fp.period_type = 'Regular' and fp.start_date <= x.end_date and fp.end_date >= x.end_date
    group by x.consolidation_group, x.data_area_id, x.fiscal_year, x.fiscal_period
),

{# join_use_nulls = 0: no holding period reads n_holding = 0, and the anchor is the event's period #}
anchors as (
    select x.consolidation_group as consolidation_group, x.data_area_id as data_area_id,
        x.fiscal_year as fiscal_year, x.fiscal_period as fiscal_period,
        if(h.n_holding = 0, x.fiscal_year, h.holding_year) as anchor_year,
        if(h.n_holding = 0, x.fiscal_period, h.holding_period) as anchor_period
    from exits as x
    left join holding as h
        on h.consolidation_group = x.consolidation_group and h.data_area_id = x.data_area_id
        and h.fiscal_year = x.fiscal_year and h.fiscal_period = x.fiscal_period
),

{# the consolidations (scenario, cycle, layer) the budget holds E in, with the Cycle's fiscal year #}
consolidations as (
    select distinct b.consolidation_group as consolidation_group, b.data_area_id as data_area_id,
        b.scenario_id as scenario_id, b.cycle as cycle, b.layer as layer, toUInt16(bc.fiscal_year) as cycle_year
    from {{ ref('gold_consolidated_budget_tb') }} as b
    inner join {{ source('epm_staging', 'budget_cycles') }} as bc
        on bc.name = b.cycle
),

equity_accounts as (
    select main_account_id, max(is_equity) as is_equity
    from {{ ref('silver_main_accounts') }}
    group by main_account_id
),

bs_accounts as (
    select distinct b.consolidation_group as consolidation_group, b.data_area_id as data_area_id,
        b.scenario_id as scenario_id, b.cycle as cycle, b.layer as layer, b.main_account as main_account
    from {{ ref('gold_consolidated_budget_tb') }} as b
    left join equity_accounts as ea
        on ea.main_account_id = b.main_account
    where b.is_balance_sheet = 1 and coalesce(ea.is_equity, 0) = 0
),

{# ARRAY JOIN on the root alone: ClickHouse reads ARRAY JOIN before JOIN and cannot fan out over joined columns #}
root_accounts as (
    select consolidation_group, acct as main_account
    from policy
    array join ['CTA', 'UNBALANCED', nci_account] as acct
),

{# the exit x each consolidation of E in the anchor's year #}
exit_consolidations as (
    select a.consolidation_group as consolidation_group, a.data_area_id as data_area_id,
        a.fiscal_year as fiscal_year, a.fiscal_period as fiscal_period,
        a.anchor_year as anchor_year, a.anchor_period as anchor_period,
        c.scenario_id as scenario_id, c.cycle as cycle, c.layer as layer
    from anchors as a
    inner join consolidations as c
        on c.consolidation_group = a.consolidation_group and c.data_area_id = a.data_area_id
    where c.cycle_year = a.anchor_year
),

accounts as (
    select distinct consolidation_group, data_area_id, fiscal_year, fiscal_period, scenario_id, cycle, layer,
        main_account
    from (
        select x.consolidation_group as consolidation_group, x.data_area_id as data_area_id,
            x.fiscal_year as fiscal_year, x.fiscal_period as fiscal_period,
            x.scenario_id as scenario_id, x.cycle as cycle, x.layer as layer, a.main_account as main_account
        from exit_consolidations as x
        inner join bs_accounts as a
            on a.consolidation_group = x.consolidation_group and a.data_area_id = x.data_area_id
            and a.scenario_id = x.scenario_id and a.cycle = x.cycle and a.layer = x.layer

        union all

        select x.consolidation_group, x.data_area_id, x.fiscal_year, x.fiscal_period,
            x.scenario_id, x.cycle, x.layer, ra.main_account
        from exit_consolidations as x
        inner join root_accounts as ra
            on ra.consolidation_group = x.consolidation_group
    )
    where main_account != ''
),

{# Q8 (a): a re-entry ends the check. 0 = never re-entered (join_use_nulls = 0). #}
reentries as (
    select x.consolidation_group as consolidation_group, x.data_area_id as data_area_id,
        x.fiscal_year as fiscal_year, x.fiscal_period as fiscal_period,
        min(toUInt32(eo.fiscal_year) * 1000 + eo.fiscal_period) as reentry_ord
    from exits as x
    inner join {{ ref('gold_budget_entity_ownership') }} as eo
        on eo.consolidation_group = x.consolidation_group and eo.data_area_id = x.data_area_id
    where eo.consolidation_method in ('full', 'proportional', 'equity') and eo.has_complete_chain = 1
      and (toUInt16(eo.fiscal_year), toUInt16(eo.fiscal_period)) > (x.fiscal_year, x.fiscal_period)
    group by x.consolidation_group, x.data_area_id, x.fiscal_year, x.fiscal_period
),

{# A, and every later declared period of the anchor's (= the Cycle's) fiscal year: the budget has no row for E
   after the exit, so its later periods are the calendar's, not the FCB's #}
check_periods_all as (
    select consolidation_group, data_area_id, fiscal_year, fiscal_period,
        anchor_year as check_year, anchor_period as check_period
    from anchors

    union all

    select x.consolidation_group, x.data_area_id, x.fiscal_year, x.fiscal_period,
        toUInt16(fp.fiscal_year) as check_year, toUInt16(fp.fiscal_period) as check_period
    from anchors as x
    inner join {{ source('epm_staging', 'fiscal_periods') }} as fp
        on toUInt16(fp.fiscal_year) = x.anchor_year
    where toUInt16(fp.fiscal_period) > x.anchor_period
),

check_periods as (
    select c.consolidation_group as consolidation_group, c.data_area_id as data_area_id,
        c.fiscal_year as fiscal_year, c.fiscal_period as fiscal_period,
        c.check_year as check_year, c.check_period as check_period
    from check_periods_all as c
    left join reentries as r
        on r.consolidation_group = c.consolidation_group and r.data_area_id = c.data_area_id
        and r.fiscal_year = c.fiscal_year and r.fiscal_period = c.fiscal_period
    where r.reentry_ord = 0 or toUInt32(c.check_year) * 1000 + c.check_period < r.reentry_ord
),

{# every signed amount on E's rows, every layer of the FCB #}
movements as (
    select consolidation_group, data_area_id, toUInt16(fiscal_year) as fiscal_year,
        toUInt16(fiscal_period) as fiscal_period, scenario_id, cycle, layer, main_account,
        toFloat64(amount) as amount
    from {{ ref('gold_fully_consolidated_budget') }}
    where data_area_id != ''
),

carried as (
    select
        a.consolidation_group as consolidation_group,
        a.data_area_id as exited_entity,
        a.fiscal_year as exit_year,
        a.fiscal_period as exit_period,
        a.scenario_id as scenario_id,
        a.cycle as cycle,
        a.layer as layer,
        c.check_year as check_year,
        c.check_period as check_period,
        a.main_account as main_account,
        sum(m.amount) as cumulative_amount
    from accounts as a
    inner join check_periods as c
        on c.consolidation_group = a.consolidation_group and c.data_area_id = a.data_area_id
        and c.fiscal_year = a.fiscal_year and c.fiscal_period = a.fiscal_period
    inner join movements as m
        on m.consolidation_group = a.consolidation_group and m.data_area_id = a.data_area_id
        and m.scenario_id = a.scenario_id and m.cycle = a.cycle and m.layer = a.layer
        and m.main_account = a.main_account
    where (m.fiscal_year, m.fiscal_period) <= (c.check_year, c.check_period)
    group by a.consolidation_group, a.data_area_id, a.fiscal_year, a.fiscal_period, a.scenario_id, a.cycle,
        a.layer, c.check_year, c.check_period, a.main_account
),

unbalanced_layers as (
    select
        consolidation_group,
        data_area_id as exited_entity,
        toUInt16(fiscal_year) as exit_year,
        toUInt16(fiscal_period) as exit_period,
        scenario_id,
        cycle,
        layer,
        toUInt16(fiscal_year) as check_year,
        toUInt16(fiscal_period) as check_period,
        '(layer)' as main_account,
        sum(toFloat64(amount)) as cumulative_amount
    from {{ ref('gold_fully_consolidated_budget') }}
    where adjustment_type = 'ownership_exit'
    group by consolidation_group, data_area_id, fiscal_year, fiscal_period, scenario_id, cycle, layer
)

select 'carried after exit' as check_name, *
from carried
where abs(cumulative_amount) > {{ materiality_floor('consolidation_group') }}

union all

select 'exit layer does not balance' as check_name, *
from unbalanced_layers
where abs(cumulative_amount) > {{ materiality_floor('consolidation_group') }}
