-- konsol#660 B2, task T1: the budget's equity pick-up for every associate, pinned line by line to hand values.
-- HMD: konsol#660 comment 7500860723; option (a) for Q1-Q5, built under the standing rule on 8 Dec 2026, NOT the
-- product owner's pick. gold_budget_equity_method posts, for every associate held at
-- 'equity' with a complete chain in gold_budget_entity_ownership, per (group, scenario, cycle, layer, associate,
-- period): EQ_INCOME = effective_ownership_pct x the net P&L of the associate's own budget rows in that layer x the
-- CONSTANT Average rate of the Cycle's Rate Set, and EQ_INVEST its negation. This test pins each line to a hand
-- value, by (group, entity, year, period, account, scenario, cycle, layer, amount). Severity ERROR: a wrong pick-up
-- is a wrong consolidated budget.
-- Fixture: test_fixtures/assert_budget_equity_method_hand_table.held_from_start.sql (must pass), case C:
--   ZZAS (EUR) is held 40% at 'equity' in ZZRG (USD) from P1. Each of P1-P3: base ZZ4000 -100 | ZZ5000 +40 |
--   ZZ1000 +60 (balance sheet, not read); board ZZ4000 -10. Cycle ZZ-CY-E1, Rate Set ZZBUD: Average 1.10,
--   Closing 1.12 (the actuals set ZZACT: 1.00, never read).
--   base:  -60 x 0.40 x 1.10 = EQ_INCOME -26.40 | EQ_INVEST +26.40 per period.
--   board: -10 x 0.40 x 1.10 = EQ_INCOME  -4.40 | EQ_INVEST  +4.40 per period.
-- Method: a two-sided multiset diff. Expected rows tag +1, the model's tag -1; a key whose tags do not cancel is a
-- missing or an extra line, and a key on both sides whose amounts differ by more than materiality_floor() is a
-- wrong amount. No EXCEPT (konsolidat#361). Only groups present in the expected table are judged, and the expected
-- rows apply only where the fixture's associate ZZAS exists, so other fixtures are unaffected.
{{ config(severity='error', enabled=var('fixture_tests', false)) }}

with expected as (
    select * from (
        select 'ZZRG' as consolidation_group, 'ZZAS' as data_area_id, toUInt16(2026) as fiscal_year, toUInt16(1) as fiscal_period,
               'EQ_INCOME' as main_account, 'ZZ_PLAN_2026' as scenario_id, 'ZZ-CY-E1' as cycle, 'base' as layer,
               toFloat64(-26.40) as amount
        union all select 'ZZRG', 'ZZAS', 2026, 1, 'EQ_INVEST', 'ZZ_PLAN_2026', 'ZZ-CY-E1', 'base', 26.40
        union all select 'ZZRG', 'ZZAS', 2026, 2, 'EQ_INCOME', 'ZZ_PLAN_2026', 'ZZ-CY-E1', 'base', -26.40
        union all select 'ZZRG', 'ZZAS', 2026, 2, 'EQ_INVEST', 'ZZ_PLAN_2026', 'ZZ-CY-E1', 'base', 26.40
        union all select 'ZZRG', 'ZZAS', 2026, 3, 'EQ_INCOME', 'ZZ_PLAN_2026', 'ZZ-CY-E1', 'base', -26.40
        union all select 'ZZRG', 'ZZAS', 2026, 3, 'EQ_INVEST', 'ZZ_PLAN_2026', 'ZZ-CY-E1', 'base', 26.40
        union all select 'ZZRG', 'ZZAS', 2026, 1, 'EQ_INCOME', 'ZZ_PLAN_2026', 'ZZ-CY-E1', 'board', -4.40
        union all select 'ZZRG', 'ZZAS', 2026, 1, 'EQ_INVEST', 'ZZ_PLAN_2026', 'ZZ-CY-E1', 'board', 4.40
        union all select 'ZZRG', 'ZZAS', 2026, 2, 'EQ_INCOME', 'ZZ_PLAN_2026', 'ZZ-CY-E1', 'board', -4.40
        union all select 'ZZRG', 'ZZAS', 2026, 2, 'EQ_INVEST', 'ZZ_PLAN_2026', 'ZZ-CY-E1', 'board', 4.40
        union all select 'ZZRG', 'ZZAS', 2026, 3, 'EQ_INCOME', 'ZZ_PLAN_2026', 'ZZ-CY-E1', 'board', -4.40
        union all select 'ZZRG', 'ZZAS', 2026, 3, 'EQ_INVEST', 'ZZ_PLAN_2026', 'ZZ-CY-E1', 'board', 4.40
    )
    where 'ZZAS' in (select data_area_id from {{ source('epm_staging', 'ownership_periods') }})
),

actual as (
    select consolidation_group, data_area_id, toUInt16(fiscal_year) as fiscal_year,
           toUInt16(fiscal_period) as fiscal_period, toString(main_account) as main_account,
           scenario_id, cycle, layer, toFloat64(amount) as amount
    from {{ ref('gold_budget_equity_method') }}
    where consolidation_group in (select consolidation_group from expected)
),

tagged as (
    select consolidation_group, data_area_id, fiscal_year, fiscal_period, main_account, scenario_id, cycle, layer,
           amount, toInt8(1) as tag
    from expected

    union all

    select consolidation_group, data_area_id, fiscal_year, fiscal_period, main_account, scenario_id, cycle, layer,
           amount, toInt8(-1) as tag
    from actual
)

select
    consolidation_group, data_area_id, fiscal_year, fiscal_period, main_account, scenario_id, cycle, layer,
    sumIf(amount, tag = 1) as expected_amount,
    sumIf(amount, tag = -1) as actual_amount,
    sum(tag) as net_rows
from tagged
group by consolidation_group, data_area_id, fiscal_year, fiscal_period, main_account, scenario_id, cycle, layer
having sum(tag) != 0
    or abs(sumIf(amount, tag = 1) - sumIf(amount, tag = -1)) > {{ materiality_floor() }}
order by consolidation_group, data_area_id, fiscal_year, fiscal_period, main_account, layer
