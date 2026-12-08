-- konsol#552 D7 (decided 18 Nov 2026 by Deepak Pai, option C; build questions taken under the standing rule,
-- 5 Dec 2026). assert_budget_exit_derecognises_carried proves the carried balances of an exited entity net to zero;
-- it does not prove WHICH lines the 'ownership_exit' layer of gold_fully_consolidated_budget posts. This test pins
-- each line to a hand value, by (group, entity, year, period, account, scenario, cycle, layer, amount).
-- Severity ERROR: a wrong exit line is a wrong consolidated budget.
-- Fixture: test_fixtures/assert_budget_exit_layer_hand_table.sql (must pass), .must_flag.sql (flags 2),
-- .retained_equity.sql, .retained_equity_later_exit.sql, .equity_from_start.sql, .multi_layer.sql and .no_budget_rows.sql
-- (must pass).
--   ZZXE, a bare exit in FY2026 P3: ZZ1000 -1,750 | ZZ2000 +125 | UNBALANCED -120 | CTA +124.60 | ZZ3500 +523.50 |
--     ZZ4960 +1,096.90 (hand values: header of assert_budget_exit_derecognises_carried).
--   ZZXD, a disposal exit in FY2026 P2 (full Business Disposal dated 2026-02-28): ZZ1000 -360 | CTA +25 |
--     ZZ4970 +335. ZZ4970 is the group's disposal_gain_loss_account; a bare exit books on exit_gain_loss_account.
-- konsol#660 B1 (T3, T5; standing rule, not the product owner's pick: Q1 a, Q3 a), a disposal that keeps a stake:
--   .retained_equity (USD, sold 70%, kept 30% at fair value 360; net assets 1,000 at P3), FY2026 P3:
--     ZZKN/ZZKA 'equity', Whole period (A):  ZZ1000 -1,000 | ZZ3600 +360 | ZZ4970 +640, no P4 line.
--     ZZKN/ZZKE as A, fair value EUR 288 at the Cycle set's Closing 1.25: the same three lines.
--     ZZKN/ZZKK kept at 'none' (IFRS 9): the same three lines, no later exit.
--     ZZKP/ZZKL 'equity' on 15 Mar, Pro-rate by days (A2, f = 16/31): ZZ4000 +51.61 | ZZ1000 -1,000 | ZZ3600 +360 |
--       ZZ4970 +588.39.
--     ZZKN/ZZKU (GBP, unrated) and ZZKB/ZZKX (blank retained_interest_account): no line at all (`absent`).
--   .retained_equity_later_exit: ZZKV/ZZKD as A in P3; its 'equity' successor ends 30 Apr (D). konsol#660 B2, task T4
--     (HMD konsol#660 comment 7500860723; standing rule, 8 Dec 2026, NOT the product owner's pick): ZZKD's own budget
--     in P4 and P5 is ZZ4000 -100 (and ZZ1000 +100). P4 pick-up (adjustment_type 'equity_method', judged here for ZZKD
--     only): EQ_INCOME -30 | EQ_INVEST +30. The exit in P4 reverses the stake and the Cycle year's EQ_INVEST:
--     ZZ3600 -360 | EQ_INVEST -30 | ZZ4960 +390 (was +360 under B1, which had no pick-up). P5 (out): nothing.
--   .equity_from_start (konsol#660 B2 review, finding 3): ZZEV/ZZEQ held 25% at 'equity' from 2020, no earlier exit
--     event (previous_ord = 0), a bare exit in P3 (Whole period). Own budget P1-P3: base ZZ4000 -100, board ZZ4000 -40
--     each. Pick-up each of P1-P3: base EQ_INCOME -25 | EQ_INVEST +25; board -10 | +10. P3 exit, per layer: base
--     EQ_INVEST -75 | ZZ4960 +75; board EQ_INVEST -30 | ZZ4960 +30.
-- konsol#660 B1 review (standing rule, 7 Dec 2026, not the product owner's pick): line 106 books once per (scenario,
-- cycle), in one layer ('base' when E has carried rows there, else the first of challenge, management, board, then by
-- name; 'base' when none), and in every approved Cycle of the exit's year, rows or not:
--   .multi_layer: ZZRN/ZZRA as A in base, plus a challenge reclass of 50 (ZZ1000 -> ZZ1100) in P2. P3 base: ZZ1000
--     -1,000 | ZZ3600 +360 | ZZ4970 +640; P3 challenge: ZZ1000 +50 | ZZ1100 -50; P4 base: ZZ3600 -360 | ZZ4960 +360.
--   .no_budget_rows: ZZRN/ZZRB as A with no budget rows: P3 base ZZ3600 +360 | ZZ4970 -360; ZZRC (not disposed) `absent`.
-- Method: a two-sided multiset diff, keyed by adjustment_type as well (EQ_INVEST is on both the pick-up and the
-- exit). Expected rows tag +1, the model's tag -1; a key whose tags do not cancel is a
-- missing or an extra line, and a key on both sides whose amounts differ by more than materiality_floor() is a
-- wrong amount. No EXCEPT (konsolidat#361). Only groups and entities present in the expected table are judged,
-- and each fixture's expected rows apply only where its gate entity exists (ZZXD, ZZKA, ZZKD, ZZEQ, ZZRA, ZZRB), so other fixtures are
-- unaffected. A (group, entity) in `absent` must have no ownership_exit line: every line of it is an extra row.
{{ config(severity='error', enabled=var('fixture_tests', false)) }}

with expected_exit as (
    select * from (
        select 'ZZXG' as consolidation_group, 'ZZXE' as data_area_id, toUInt16(2026) as fiscal_year, toUInt16(3) as fiscal_period,
               'ZZ1000' as main_account, 'ZZ_PLAN_2026' as scenario_id, 'ZZ-CY-X1' as cycle, 'base' as layer,
               toFloat64(-1750) as amount
        union all select 'ZZXG', 'ZZXE', 2026, 3, 'ZZ2000', 'ZZ_PLAN_2026', 'ZZ-CY-X1', 'base', 125
        union all select 'ZZXG', 'ZZXE', 2026, 3, 'UNBALANCED', 'ZZ_PLAN_2026', 'ZZ-CY-X1', 'base', -120
        union all select 'ZZXG', 'ZZXE', 2026, 3, 'CTA', 'ZZ_PLAN_2026', 'ZZ-CY-X1', 'base', 124.60
        union all select 'ZZXG', 'ZZXE', 2026, 3, 'ZZ3500', 'ZZ_PLAN_2026', 'ZZ-CY-X1', 'base', 523.50
        union all select 'ZZXG', 'ZZXE', 2026, 3, 'ZZ4960', 'ZZ_PLAN_2026', 'ZZ-CY-X1', 'base', 1096.90
        union all select 'ZZXG', 'ZZXD', 2026, 2, 'ZZ1000', 'ZZ_PLAN_2026', 'ZZ-CY-X1', 'base', -360
        union all select 'ZZXG', 'ZZXD', 2026, 2, 'CTA', 'ZZ_PLAN_2026', 'ZZ-CY-X1', 'base', 25
        union all select 'ZZXG', 'ZZXD', 2026, 2, 'ZZ4970', 'ZZ_PLAN_2026', 'ZZ-CY-X1', 'base', 335
    )
    where 'ZZXD' in (select data_area_id from {{ source('epm_staging', 'ownership_periods') }})

    union all

    select * from (
        select 'ZZKN' as consolidation_group, 'ZZKA' as data_area_id, toUInt16(2026) as fiscal_year, toUInt16(3) as fiscal_period,
               'ZZ1000' as main_account, 'ZZ_PLAN_2026' as scenario_id, 'ZZ-CY-X1' as cycle, 'base' as layer,
               toFloat64(-1000) as amount
        union all select 'ZZKN', 'ZZKA', 2026, 3, 'ZZ3600', 'ZZ_PLAN_2026', 'ZZ-CY-X1', 'base', 360
        union all select 'ZZKN', 'ZZKA', 2026, 3, 'ZZ4970', 'ZZ_PLAN_2026', 'ZZ-CY-X1', 'base', 640
        union all select 'ZZKN', 'ZZKE', 2026, 3, 'ZZ1000', 'ZZ_PLAN_2026', 'ZZ-CY-X1', 'base', -1000
        union all select 'ZZKN', 'ZZKE', 2026, 3, 'ZZ3600', 'ZZ_PLAN_2026', 'ZZ-CY-X1', 'base', 360
        union all select 'ZZKN', 'ZZKE', 2026, 3, 'ZZ4970', 'ZZ_PLAN_2026', 'ZZ-CY-X1', 'base', 640
        union all select 'ZZKN', 'ZZKK', 2026, 3, 'ZZ1000', 'ZZ_PLAN_2026', 'ZZ-CY-X1', 'base', -1000
        union all select 'ZZKN', 'ZZKK', 2026, 3, 'ZZ3600', 'ZZ_PLAN_2026', 'ZZ-CY-X1', 'base', 360
        union all select 'ZZKN', 'ZZKK', 2026, 3, 'ZZ4970', 'ZZ_PLAN_2026', 'ZZ-CY-X1', 'base', 640
        union all select 'ZZKP', 'ZZKL', 2026, 3, 'ZZ4000', 'ZZ_PLAN_2026', 'ZZ-CY-X1', 'base', 51.612903
        union all select 'ZZKP', 'ZZKL', 2026, 3, 'ZZ1000', 'ZZ_PLAN_2026', 'ZZ-CY-X1', 'base', -1000
        union all select 'ZZKP', 'ZZKL', 2026, 3, 'ZZ3600', 'ZZ_PLAN_2026', 'ZZ-CY-X1', 'base', 360
        union all select 'ZZKP', 'ZZKL', 2026, 3, 'ZZ4970', 'ZZ_PLAN_2026', 'ZZ-CY-X1', 'base', 588.387097
    )
    where 'ZZKA' in (select data_area_id from {{ source('epm_staging', 'ownership_periods') }})

    union all

    select * from (
        select 'ZZKV' as consolidation_group, 'ZZKD' as data_area_id, toUInt16(2026) as fiscal_year, toUInt16(3) as fiscal_period,
               'ZZ1000' as main_account, 'ZZ_PLAN_2026' as scenario_id, 'ZZ-CY-X1' as cycle, 'base' as layer,
               toFloat64(-1000) as amount
        union all select 'ZZKV', 'ZZKD', 2026, 3, 'ZZ3600', 'ZZ_PLAN_2026', 'ZZ-CY-X1', 'base', 360
        union all select 'ZZKV', 'ZZKD', 2026, 3, 'ZZ4970', 'ZZ_PLAN_2026', 'ZZ-CY-X1', 'base', 640
        union all select 'ZZKV', 'ZZKD', 2026, 4, 'ZZ3600', 'ZZ_PLAN_2026', 'ZZ-CY-X1', 'base', -360
        union all select 'ZZKV', 'ZZKD', 2026, 4, 'EQ_INVEST', 'ZZ_PLAN_2026', 'ZZ-CY-X1', 'base', -30
        union all select 'ZZKV', 'ZZKD', 2026, 4, 'ZZ4960', 'ZZ_PLAN_2026', 'ZZ-CY-X1', 'base', 390
    )
    where 'ZZKD' in (select data_area_id from {{ source('epm_staging', 'ownership_periods') }})

    union all

    select * from (
        select 'ZZEV' as consolidation_group, 'ZZEQ' as data_area_id, toUInt16(2026) as fiscal_year, toUInt16(3) as fiscal_period,
               'EQ_INVEST' as main_account, 'ZZ_PLAN_2026' as scenario_id, 'ZZ-CY-X1' as cycle, 'base' as layer,
               toFloat64(-75) as amount
        union all select 'ZZEV', 'ZZEQ', 2026, 3, 'ZZ4960', 'ZZ_PLAN_2026', 'ZZ-CY-X1', 'base', 75
        union all select 'ZZEV', 'ZZEQ', 2026, 3, 'EQ_INVEST', 'ZZ_PLAN_2026', 'ZZ-CY-X1', 'board', -30
        union all select 'ZZEV', 'ZZEQ', 2026, 3, 'ZZ4960', 'ZZ_PLAN_2026', 'ZZ-CY-X1', 'board', 30
    )
    where 'ZZEQ' in (select data_area_id from {{ source('epm_staging', 'ownership_periods') }})

    union all

    select * from (
        select 'ZZRN' as consolidation_group, 'ZZRA' as data_area_id, toUInt16(2026) as fiscal_year, toUInt16(3) as fiscal_period,
               'ZZ1000' as main_account, 'ZZ_PLAN_2026' as scenario_id, 'ZZ-CY-X1' as cycle, 'base' as layer,
               toFloat64(-1000) as amount
        union all select 'ZZRN', 'ZZRA', 2026, 3, 'ZZ3600', 'ZZ_PLAN_2026', 'ZZ-CY-X1', 'base', 360
        union all select 'ZZRN', 'ZZRA', 2026, 3, 'ZZ4970', 'ZZ_PLAN_2026', 'ZZ-CY-X1', 'base', 640
        union all select 'ZZRN', 'ZZRA', 2026, 3, 'ZZ1000', 'ZZ_PLAN_2026', 'ZZ-CY-X1', 'challenge', 50
        union all select 'ZZRN', 'ZZRA', 2026, 3, 'ZZ1100', 'ZZ_PLAN_2026', 'ZZ-CY-X1', 'challenge', -50
        union all select 'ZZRN', 'ZZRA', 2026, 4, 'ZZ3600', 'ZZ_PLAN_2026', 'ZZ-CY-X1', 'base', -360
        union all select 'ZZRN', 'ZZRA', 2026, 4, 'ZZ4960', 'ZZ_PLAN_2026', 'ZZ-CY-X1', 'base', 360
    )
    where 'ZZRA' in (select data_area_id from {{ source('epm_staging', 'ownership_periods') }})

    union all

    select * from (
        select 'ZZRN' as consolidation_group, 'ZZRB' as data_area_id, toUInt16(2026) as fiscal_year, toUInt16(3) as fiscal_period,
               'ZZ3600' as main_account, 'ZZ_PLAN_2026' as scenario_id, 'ZZ-CY-X1' as cycle, 'base' as layer,
               toFloat64(360) as amount
        union all select 'ZZRN', 'ZZRB', 2026, 3, 'ZZ4970', 'ZZ_PLAN_2026', 'ZZ-CY-X1', 'base', -360
    )
    where 'ZZRB' in (select data_area_id from {{ source('epm_staging', 'ownership_periods') }})
),

{# (group, entity) pairs whose 'equity_method' lines are judged too (konsol#660 B2 T4): every pick-up line of E #}
equity_judged as (
    select 'ZZKV' as consolidation_group, 'ZZKD' as data_area_id
    where 'ZZKD' in (select data_area_id from {{ source('epm_staging', 'ownership_periods') }})

    union all

    select 'ZZEV' as consolidation_group, 'ZZEQ' as data_area_id
    where 'ZZEQ' in (select data_area_id from {{ source('epm_staging', 'ownership_periods') }})
),

expected as (
    select consolidation_group, data_area_id, fiscal_year, fiscal_period, main_account, scenario_id, cycle, layer,
           'ownership_exit' as adjustment_type, amount
    from expected_exit

    union all

    select * from (
        select 'ZZKV' as consolidation_group, 'ZZKD' as data_area_id, toUInt16(2026) as fiscal_year, toUInt16(4) as fiscal_period,
               'EQ_INCOME' as main_account, 'ZZ_PLAN_2026' as scenario_id, 'ZZ-CY-X1' as cycle, 'base' as layer,
               'equity_method' as adjustment_type, toFloat64(-30) as amount
        union all select 'ZZKV', 'ZZKD', 2026, 4, 'EQ_INVEST', 'ZZ_PLAN_2026', 'ZZ-CY-X1', 'base', 'equity_method', 30
    )
    where 'ZZKD' in (select data_area_id from {{ source('epm_staging', 'ownership_periods') }})

    union all

    select * from (
        select 'ZZEV' as consolidation_group, 'ZZEQ' as data_area_id, toUInt16(2026) as fiscal_year, toUInt16(1) as fiscal_period,
               'EQ_INCOME' as main_account, 'ZZ_PLAN_2026' as scenario_id, 'ZZ-CY-X1' as cycle, 'base' as layer,
               'equity_method' as adjustment_type, toFloat64(-25) as amount
        union all select 'ZZEV', 'ZZEQ', 2026, 1, 'EQ_INVEST', 'ZZ_PLAN_2026', 'ZZ-CY-X1', 'base', 'equity_method', 25
        union all select 'ZZEV', 'ZZEQ', 2026, 2, 'EQ_INCOME', 'ZZ_PLAN_2026', 'ZZ-CY-X1', 'base', 'equity_method', -25
        union all select 'ZZEV', 'ZZEQ', 2026, 2, 'EQ_INVEST', 'ZZ_PLAN_2026', 'ZZ-CY-X1', 'base', 'equity_method', 25
        union all select 'ZZEV', 'ZZEQ', 2026, 3, 'EQ_INCOME', 'ZZ_PLAN_2026', 'ZZ-CY-X1', 'base', 'equity_method', -25
        union all select 'ZZEV', 'ZZEQ', 2026, 3, 'EQ_INVEST', 'ZZ_PLAN_2026', 'ZZ-CY-X1', 'base', 'equity_method', 25
        union all select 'ZZEV', 'ZZEQ', 2026, 1, 'EQ_INCOME', 'ZZ_PLAN_2026', 'ZZ-CY-X1', 'board', 'equity_method', -10
        union all select 'ZZEV', 'ZZEQ', 2026, 1, 'EQ_INVEST', 'ZZ_PLAN_2026', 'ZZ-CY-X1', 'board', 'equity_method', 10
        union all select 'ZZEV', 'ZZEQ', 2026, 2, 'EQ_INCOME', 'ZZ_PLAN_2026', 'ZZ-CY-X1', 'board', 'equity_method', -10
        union all select 'ZZEV', 'ZZEQ', 2026, 2, 'EQ_INVEST', 'ZZ_PLAN_2026', 'ZZ-CY-X1', 'board', 'equity_method', 10
        union all select 'ZZEV', 'ZZEQ', 2026, 3, 'EQ_INCOME', 'ZZ_PLAN_2026', 'ZZ-CY-X1', 'board', 'equity_method', -10
        union all select 'ZZEV', 'ZZEQ', 2026, 3, 'EQ_INVEST', 'ZZ_PLAN_2026', 'ZZ-CY-X1', 'board', 'equity_method', 10
    )
    where 'ZZEQ' in (select data_area_id from {{ source('epm_staging', 'ownership_periods') }})
),

{# (group, entity) pairs that must post no ownership_exit line (konsol#660 B1 T3: an unrated or unaccounted stake) #}
absent as (
    select * from (
        select 'ZZKN' as consolidation_group, 'ZZKU' as data_area_id
        union all select 'ZZKB', 'ZZKX'
    )
    where 'ZZKA' in (select data_area_id from {{ source('epm_staging', 'ownership_periods') }})

    union all

    {# .no_budget_rows: ZZRC is never disposed #}
    select 'ZZRN' as consolidation_group, 'ZZRC' as data_area_id
    where 'ZZRB' in (select data_area_id from {{ source('epm_staging', 'ownership_periods') }})
),

actual as (
    select consolidation_group, data_area_id, toUInt16(fiscal_year) as fiscal_year,
           toUInt16(fiscal_period) as fiscal_period, toString(main_account) as main_account,
           scenario_id, cycle, layer, toString(adjustment_type) as adjustment_type, toFloat64(amount) as amount
    from {{ ref('gold_fully_consolidated_budget') }}
    where (adjustment_type = 'ownership_exit'
           and ((consolidation_group in (select consolidation_group from expected)
                 and data_area_id in (select data_area_id from expected))
                or (consolidation_group, data_area_id) in (select consolidation_group, data_area_id from absent)))
       or (adjustment_type = 'equity_method'
           and (consolidation_group, data_area_id) in (select consolidation_group, data_area_id from equity_judged))
),

tagged as (
    select consolidation_group, data_area_id, fiscal_year, fiscal_period, main_account, scenario_id, cycle, layer,
           adjustment_type, amount, toInt8(1) as tag
    from expected

    union all

    select consolidation_group, data_area_id, fiscal_year, fiscal_period, main_account, scenario_id, cycle, layer,
           adjustment_type, amount, toInt8(-1) as tag
    from actual
)

select
    consolidation_group, data_area_id, fiscal_year, fiscal_period, main_account, scenario_id, cycle, layer, adjustment_type,
    sumIf(amount, tag = 1) as expected_amount,
    sumIf(amount, tag = -1) as actual_amount,
    sum(tag) as net_rows
from tagged
group by consolidation_group, data_area_id, fiscal_year, fiscal_period, main_account, scenario_id, cycle, layer,
         adjustment_type
having sum(tag) != 0
    or abs(sumIf(amount, tag = 1) - sumIf(amount, tag = -1)) > {{ materiality_floor() }}
order by consolidation_group, data_area_id, fiscal_year, fiscal_period, main_account
