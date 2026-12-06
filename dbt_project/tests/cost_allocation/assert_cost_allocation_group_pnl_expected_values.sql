-- The group view's hand table, value by value (konsol#269 option E, final
-- stage). Conservation, the tie to the CTB and the exclusion lists hold for any
-- view that multiplies the right columns; only the numbers show that the rate
-- is the CTB's per account, that the share is 1.0 for a full subsidiary and the
-- operator's share for a joint operation, that an account the CTB does not hold
-- takes the entity-period rate by its declared fx_method, that a pro-rated deal
-- period's fraction is applied to allocated_amount as well as to booked_amount,
-- that the year-end close row is present and carries the close's adjustment,
-- and that every row carries the group's currency and the method. Three built
-- fixtures feed it, each its own block below; group ZZG presents in USD, the
-- actual scenario is ZZSC, the year is 2026, the runs allocate on one budget
-- dimension. A block is expected when its entity-periods are in EITHER input
-- (the allocated P&L or the CTB), so dropping an entity from one input, or one
-- period's rows, is a difference and not an empty pass (konsol#757 review
-- round 2, m-b); only a fixture with none of the block's rows leaves it out,
-- which is how the two CI legs that enable fixture-only tests pass on their
-- own data.
--   Fixture expected_values, 2026 P1 (clean):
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
--   Fixture disposal_pro_rate, 2026 P6 (konsol#757 review round 2, m-a):
--   ZZE1 sold on 20 June under 'Pro-rate by days'; P6 has 30 days, the group
--     did not hold 10 of them, period_fraction 2/3 (0.666667 at 6 places).
--     The same run as P1 above at Average 1.1: IT/ZZ6000 1,000 x 1.1 x 2/3 =
--     733.333333, -733.333333, 0; Sales/ZZ6000 0, 600 x 1.1 x 2/3 = 440, 440;
--     Ops/ZZ6999 0, 400 x 1.1 x 2/3 = 293.333333, 293.333333 (entity_period);
--     Sales/ZZ4000 -5,000 x 1.1 x 2/3 = -3,666.666667. booked_ties_to_ctb
--     cannot see allocated_amount; these values do, so a view that cut booked
--     and left allocated whole fails here (the .must_flag twin, journal lines
--     dropped, flags 8).
--   Fixture year_end_close, 2026 P1, P2 and P13 (review M2; round 2, m-b):
--   ZZE3 books in EUR, full at 70%: 1,000 on ZZ6000 in P1 at 1.1 and in P2 at
--     1.3, IT -> Sales in full each period: IT/ZZ6000 1,100 -1,100 0 and
--     Sales/ZZ6000 0 1,100 1,100 in P1; 1,300 -1,300 0 and 0 1,300 1,300 in
--     P2. P13 holds the synthesized close of IT/ZZ6000, -2,000 at 1.0 with the
--     core's close mark: close_adjustment = 2,000 x 1.0 - 2,400 = -400 and the
--     row is -2,400 0 -2,400, no run. The row's presence is the point: a view
--     without it still ties and still nets (nothing to compare), and only the
--     hand table misses it (the .must_flag twin, P13 dropped, flags 1).
-- The names are fixture data, so the test is enabled only under the fixture
-- gate (var fixture_only_tests, which scripts/fixture_gate.py passes to a
-- fixture that names the test); on a real site it does not exist. UNION ALL +
-- GROUP BY multiset diff of the whole row, never EXCEPT (konsolidat#361) and no
-- join (join_use_nulls=0 would fill a missing side with 0). The group amounts,
-- the fraction and the close adjustment are Float64 products and are compared
-- rounded to 6 places on both sides. Rows returned are violations: imbalance
-- +1 is an expected row the view lacks, -1 a view row not expected; a wrong
-- value shows as one of each.
{{ config(enabled=var('fixture_only_tests', false)) }}
with hand as (
    -- (entity, period, member, account, group currency, method, share, rate,
    --  rate_source, period_fraction, close_adjustment, booked, allocated,
    --  after, runs)
    select arrayJoin([
            ('ZZE1', 1, 'ZZIT', 'ZZ6000', 'USD', 'full', 1.0, 1.1, 'account', 1.0, 0, 1100, -1100, 0, ['ZZR1']),
            ('ZZE1', 1, 'ZZSA', 'ZZ6000', 'USD', 'full', 1.0, 1.1, 'account', 1.0, 0, 0, 660, 660, ['ZZR1']),
            ('ZZE1', 1, 'ZZOP', 'ZZ6999', 'USD', 'full', 1.0, 1.1, 'entity_period', 1.0, 0, 0, 440, 440, ['ZZR1']),
            ('ZZE1', 1, 'ZZSA', 'ZZ4000', 'USD', 'full', 1.0, 1.1, 'account', 1.0, 0, -5500, 0, -5500, emptyArrayString()),
            ('ZZE1', 1, 'ZZOP', 'ZZ7000', 'USD', 'full', 1.0, 1.2, 'account', 1.0, 0, 120, 0, 120, emptyArrayString()),
            ('ZZE2', 1, 'ZZIT', 'ZZ6000', 'USD', 'proportional', 0.5, 1.0, 'account', 1.0, 0, 200, -200, 0, ['ZZR2']),
            ('ZZE2', 1, 'ZZOP', 'ZZ6000', 'USD', 'proportional', 0.5, 1.0, 'account', 1.0, 0, 0, 200, 200, ['ZZR2']),
            ('ZZE2', 1, 'ZZSA', 'ZZ4000', 'USD', 'proportional', 0.5, 1.0, 'account', 1.0, 0, -1000, 0, -1000, emptyArrayString())]) as m
    from (select 1) as one_clean
    where (select count() from {{ ref('gold_cost_allocation_pnl') }}
           where scenario_id = 'ZZSC' and data_area_id in ('ZZE1', 'ZZE2') and fiscal_year = 2026 and fiscal_period = 1)
        + (select count() from {{ ref('gold_consolidated_trial_balance') }}
           where consolidation_group = 'ZZG' and data_area_id in ('ZZE1', 'ZZE2')
             and toUInt16(fiscal_year) = 2026 and toUInt8(fiscal_period) = 1) > 0

    union all

    select arrayJoin([
            ('ZZE1', 6, 'ZZIT', 'ZZ6000', 'USD', 'full', 1.0, 1.1, 'account', 0.666667, 0, 733.333333, -733.333333, 0, ['ZZR1']),
            ('ZZE1', 6, 'ZZSA', 'ZZ6000', 'USD', 'full', 1.0, 1.1, 'account', 0.666667, 0, 0, 440, 440, ['ZZR1']),
            ('ZZE1', 6, 'ZZOP', 'ZZ6999', 'USD', 'full', 1.0, 1.1, 'entity_period', 0.666667, 0, 0, 293.333333, 293.333333, ['ZZR1']),
            ('ZZE1', 6, 'ZZSA', 'ZZ4000', 'USD', 'full', 1.0, 1.1, 'account', 0.666667, 0, -3666.666667, 0, -3666.666667, emptyArrayString())]) as m
    from (select 1) as one_disposal_pro_rate
    where (select count() from {{ ref('gold_cost_allocation_pnl') }}
           where scenario_id = 'ZZSC' and data_area_id = 'ZZE1' and fiscal_year = 2026 and fiscal_period = 6)
        + (select count() from {{ ref('gold_consolidated_trial_balance') }}
           where consolidation_group = 'ZZG' and data_area_id = 'ZZE1'
             and toUInt16(fiscal_year) = 2026 and toUInt8(fiscal_period) = 6) > 0

    union all

    select arrayJoin([
            ('ZZE3', 1, 'ZZIT', 'ZZ6000', 'USD', 'full', 1.0, 1.1, 'account', 1.0, 0, 1100, -1100, 0, ['ZZR1']),
            ('ZZE3', 1, 'ZZSA', 'ZZ6000', 'USD', 'full', 1.0, 1.1, 'account', 1.0, 0, 0, 1100, 1100, ['ZZR1']),
            ('ZZE3', 2, 'ZZIT', 'ZZ6000', 'USD', 'full', 1.0, 1.3, 'account', 1.0, 0, 1300, -1300, 0, ['ZZR2']),
            ('ZZE3', 2, 'ZZSA', 'ZZ6000', 'USD', 'full', 1.0, 1.3, 'account', 1.0, 0, 0, 1300, 1300, ['ZZR2']),
            ('ZZE3', 13, 'ZZIT', 'ZZ6000', 'USD', 'full', 1.0, 1.0, 'account', 1.0, -400, -2400, 0, -2400, emptyArrayString())]) as m
    from (select 1) as one_year_end_close
    where (select count() from {{ ref('gold_cost_allocation_pnl') }}
           where scenario_id = 'ZZSC' and data_area_id = 'ZZE3' and fiscal_year = 2026)
        + (select count() from {{ ref('gold_consolidated_trial_balance') }}
           where consolidation_group = 'ZZG' and data_area_id = 'ZZE3' and toUInt16(fiscal_year) = 2026) > 0
),

expected as (
    select
        tupleElement(m, 1) as data_area_id,
        toUInt8(tupleElement(m, 2)) as fiscal_period,
        tupleElement(m, 3) as member,
        tupleElement(m, 4) as main_account,
        tupleElement(m, 5) as group_currency,
        tupleElement(m, 6) as consolidation_method,
        toFloat64(tupleElement(m, 7)) as group_share,
        toFloat64(tupleElement(m, 8)) as translation_rate,
        tupleElement(m, 9) as rate_source,
        round(toFloat64(tupleElement(m, 10)), 6) as period_fraction,
        round(toFloat64(tupleElement(m, 11)), 6) as close_adjustment,
        round(toFloat64(tupleElement(m, 12)), 6) as booked_amount,
        round(toFloat64(tupleElement(m, 13)), 6) as allocated_amount,
        round(toFloat64(tupleElement(m, 14)), 6) as after_amount,
        tupleElement(m, 15) as runs
    from hand
),

actual as (
    select
        data_area_id, fiscal_period, member, main_account, group_currency, consolidation_method,
        group_share, translation_rate, rate_source,
        round(period_fraction, 6) as period_fraction,
        round(close_adjustment, 6) as close_adjustment,
        round(booked_amount, 6) as booked_amount,
        round(allocated_amount, 6) as allocated_amount,
        round(after_amount, 6) as after_amount,
        runs
    from {{ ref('gold_cost_allocation_group_pnl') }}
    where consolidation_group = 'ZZG' and scenario_id = 'ZZSC' and fiscal_year = 2026
)

select
    data_area_id, fiscal_period, member, main_account, group_currency, consolidation_method,
    group_share, translation_rate, rate_source, period_fraction, close_adjustment,
    booked_amount, allocated_amount, after_amount, runs,
    sum(side) as imbalance
from (
    select
        data_area_id, fiscal_period, member, main_account, group_currency, consolidation_method,
        group_share, translation_rate, rate_source, period_fraction, close_adjustment,
        booked_amount, allocated_amount, after_amount, runs,
        1 as side
    from expected
    union all
    select
        data_area_id, fiscal_period, member, main_account, group_currency, consolidation_method,
        group_share, translation_rate, rate_source, period_fraction, close_adjustment,
        booked_amount, allocated_amount, after_amount, runs,
        -1 as side
    from actual
)
group by
    data_area_id, fiscal_period, member, main_account, group_currency, consolidation_method,
    group_share, translation_rate, rate_source, period_fraction, close_adjustment,
    booked_amount, allocated_amount, after_amount, runs
having imbalance != 0
