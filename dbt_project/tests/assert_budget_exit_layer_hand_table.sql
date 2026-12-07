-- konsol#552 D7 (decided 18 Nov 2026 by Deepak Pai, option C; build questions taken under the standing rule,
-- 5 Dec 2026). assert_budget_exit_derecognises_carried proves the carried balances of an exited entity net to zero;
-- it does not prove WHICH lines the 'ownership_exit' layer of gold_fully_consolidated_budget posts. This test pins
-- each line to a hand value, by (group, entity, year, period, account, scenario, cycle, layer, amount).
-- Severity ERROR: a wrong exit line is a wrong consolidated budget.
-- Fixture: test_fixtures/assert_budget_exit_layer_hand_table.sql (must pass), .must_flag.sql (flags 2).
--   ZZXE, a bare exit in FY2026 P3: ZZ1000 -1,750 | ZZ2000 +125 | UNBALANCED -120 | CTA +124.60 | ZZ3500 +523.50 |
--     ZZ4960 +1,096.90 (hand values: header of assert_budget_exit_derecognises_carried).
--   ZZXD, a disposal exit in FY2026 P2 (full Business Disposal dated 2026-02-28): ZZ1000 -360 | CTA +25 |
--     ZZ4970 +335. ZZ4970 is the group's disposal_gain_loss_account; a bare exit books on exit_gain_loss_account.
-- Method: a two-sided multiset diff. Expected rows tag +1, the model's tag -1; a key whose tags do not cancel is a
-- missing or an extra line, and a key on both sides whose amounts differ by more than materiality_floor() is a
-- wrong amount. No EXCEPT (konsolidat#361). Only groups and entities present in the expected table are judged,
-- and the expected table applies only where the fixture's entity ZZXD exists, so other fixtures are unaffected.
{{ config(severity='error', enabled=var('fixture_tests', false)) }}

with expected as (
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
),

actual as (
    select consolidation_group, data_area_id, toUInt16(fiscal_year) as fiscal_year,
           toUInt16(fiscal_period) as fiscal_period, toString(main_account) as main_account,
           scenario_id, cycle, layer, toFloat64(amount) as amount
    from {{ ref('gold_fully_consolidated_budget') }}
    where adjustment_type = 'ownership_exit'
      and consolidation_group in (select consolidation_group from expected)
      and data_area_id in (select data_area_id from expected)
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
order by consolidation_group, data_area_id, fiscal_year, fiscal_period, main_account
