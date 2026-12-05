-- The group view's hand table, value by value (konsol#269 option E, final
-- stage). Conservation, the tie to the CTB and the exclusion lists hold for any
-- view that multiplies the right columns; only the numbers show that the rate
-- is the CTB's per account, that the share is 1.0 for a full subsidiary and the
-- operator's share for a joint operation, that an account the CTB does not hold
-- takes the entity-period rate by its declared fx_method, and that every row
-- carries the group's currency and the method. Fixture group ZZG presents in
-- USD; the actual scenario is ZZSC; 2026 P1; the runs allocate on one budget
-- dimension.
--   ZZE1 books in EUR, full at 70% (share 1.0): Average 1.1, Closing 1.2.
--     ZZ6000 (average) IT 1,000 -> Sales 600, Ops 400 on ZZ6999 (a declared
--     allocation account with no trial balance row: rate_source entity_period,
--     the Average rate as the chart declares it). ZZ4000 revenue at Sales
--     -5,000, untouched. ZZ7000, a P&L account the chart declares at closing,
--     Ops 100: the CTB row carries 1.2, and so does the view.
--     In USD: IT/ZZ6000 1,100 -1,100 0; Sales/ZZ6000 0 660 660; Ops/ZZ6999
--     0 440 440; Sales/ZZ4000 -5,500; Ops/ZZ7000 120.
--   ZZE2 books in USD, proportional at 50% (share 0.5), every rate 1.0:
--     ZZ6000 IT 400 -> Ops 400; ZZ4000 at Sales -2,000.
--     In USD at the operator's share: IT/ZZ6000 200 -200 0; Ops/ZZ6000 0 200
--     200; Sales/ZZ4000 -1,000.
-- The names are fixture data, so the test is enabled only under the fixture
-- gate (var fixture_only_tests, which scripts/fixture_gate.py passes to a
-- fixture that names the test); on a real site it does not exist. The expected
-- side is empty unless the fixture's allocated P&L rows are present, so the two
-- CI legs that enable fixture-only tests pass on their own data. UNION ALL +
-- GROUP BY multiset diff of the whole row, never EXCEPT (konsolidat#361) and no
-- join (join_use_nulls=0 would fill a missing side with 0). The group amounts
-- are Float64 products and are compared rounded to 6 places. Rows returned are
-- violations: imbalance +1 is an expected row the view lacks, -1 a view row not
-- expected; a wrong value shows as one of each.
{{ config(enabled=var('fixture_only_tests', false)) }}
with expected as (
    select
        tupleElement(x.m, 1) as data_area_id,
        tupleElement(x.m, 2) as member,
        tupleElement(x.m, 3) as main_account,
        tupleElement(x.m, 4) as group_currency,
        tupleElement(x.m, 5) as consolidation_method,
        toFloat64(tupleElement(x.m, 6)) as group_share,
        toFloat64(tupleElement(x.m, 7)) as translation_rate,
        tupleElement(x.m, 8) as rate_source,
        toFloat64(tupleElement(x.m, 9)) as booked_amount,
        toFloat64(tupleElement(x.m, 10)) as allocated_amount,
        toFloat64(tupleElement(x.m, 11)) as after_amount,
        tupleElement(x.m, 12) as runs
    from (
        select arrayJoin([
            ('ZZE1', 'ZZIT', 'ZZ6000', 'USD', 'full', 1.0, 1.1, 'account', 1100, -1100, 0, ['ZZR1']),
            ('ZZE1', 'ZZSA', 'ZZ6000', 'USD', 'full', 1.0, 1.1, 'account', 0, 660, 660, ['ZZR1']),
            ('ZZE1', 'ZZOP', 'ZZ6999', 'USD', 'full', 1.0, 1.1, 'entity_period', 0, 440, 440, ['ZZR1']),
            ('ZZE1', 'ZZSA', 'ZZ4000', 'USD', 'full', 1.0, 1.1, 'account', -5500, 0, -5500, emptyArrayString()),
            ('ZZE1', 'ZZOP', 'ZZ7000', 'USD', 'full', 1.0, 1.2, 'account', 120, 0, 120, emptyArrayString()),
            ('ZZE2', 'ZZIT', 'ZZ6000', 'USD', 'proportional', 0.5, 1.0, 'account', 200, -200, 0, ['ZZR2']),
            ('ZZE2', 'ZZOP', 'ZZ6000', 'USD', 'proportional', 0.5, 1.0, 'account', 0, 200, 200, ['ZZR2']),
            ('ZZE2', 'ZZSA', 'ZZ4000', 'USD', 'proportional', 0.5, 1.0, 'account', -1000, 0, -1000, emptyArrayString())]) as m
    ) as x
    where (select count() from {{ ref('gold_cost_allocation_pnl') }}
           where scenario_id = 'ZZSC' and data_area_id in ('ZZE1', 'ZZE2') and fiscal_year = 2026 and fiscal_period = 1) > 0
),

actual as (
    select
        data_area_id, member, main_account, group_currency, consolidation_method,
        group_share, translation_rate, rate_source,
        round(booked_amount, 6) as booked_amount,
        round(allocated_amount, 6) as allocated_amount,
        round(after_amount, 6) as after_amount,
        runs
    from {{ ref('gold_cost_allocation_group_pnl') }}
    where consolidation_group = 'ZZG' and scenario_id = 'ZZSC' and fiscal_year = 2026 and fiscal_period = 1
)

select
    data_area_id, member, main_account, group_currency, consolidation_method,
    group_share, translation_rate, rate_source, booked_amount, allocated_amount, after_amount, runs,
    sum(side) as imbalance
from (
    select
        data_area_id, member, main_account, group_currency, consolidation_method,
        group_share, translation_rate, rate_source, booked_amount, allocated_amount, after_amount, runs,
        1 as side
    from expected
    union all
    select
        data_area_id, member, main_account, group_currency, consolidation_method,
        group_share, translation_rate, rate_source, booked_amount, allocated_amount, after_amount, runs,
        -1 as side
    from actual
)
group by
    data_area_id, member, main_account, group_currency, consolidation_method,
    group_share, translation_rate, rate_source, booked_amount, allocated_amount, after_amount, runs
having imbalance != 0
