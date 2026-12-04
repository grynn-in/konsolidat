-- A period with no run still has its booked P&L in the allocated P&L (konsol#269
-- option E, stage B; scope amended 5 Dec 2026, review of konsolidat#410). The
-- report's Year to Date view sums periods 1..P. If the model held only the
-- periods that have allocation lines, a year with runs in P1 and P3 but not P2
-- would sum P1 and P3 and silently leave out P2's whole booked P&L. So the scope
-- is every (scenario, entity, year, dimension) with a line in ANY period of the
-- year, crossed with every period the scenario trial balance holds for that
-- (scenario, entity, year): a period with no run shows booked = the trial
-- balance, allocated 0, runs [], after = booked. A year with no run at all has
-- no rows (the report says so rather than showing booked as if allocated).
-- The values belong to fixture runs ZZEP (P1, the worked example) and ZZEY (P3,
-- Direct: IT's 1,000 on ZZ6000 all to Sales) of ZZSC/ZZE1 2026, with trial
-- balance rows in P1, P2 and P3 and one in 2025 P12 that must not appear:
--   P2 (no run): IT/ZZ6000 1,000; HR/ZZ6000 400; Sales/ZZ4000 -5,500; all
--      allocated 0, runs [].
--   P3 (ZZEY):   IT/ZZ6000 1,000 - 1,000 = 0; Sales/ZZ6000 0 + 1,000;
--      Sales/ZZ4000 -6,000 untouched.
-- P1 is assert_cost_allocation_pnl_expected_values' job. The names are fixture
-- data, so the test is enabled only under the fixture gate (var
-- fixture_only_tests). UNION ALL + GROUP BY multiset diff of the whole row, never
-- EXCEPT (konsolidat#361), no join (join_use_nulls=0). Rows returned are
-- violations: imbalance +1 is an expected row the model lacks (a dropped
-- period), -1 a model row not expected (a wrong value, or a year with no run).
{{ config(enabled=var('fixture_only_tests', false)) }}
with expected as (
    select
        toUInt16(tupleElement(x.m, 1)) as fiscal_year,
        toUInt8(tupleElement(x.m, 2)) as fiscal_period,
        tupleElement(x.m, 3) as member,
        tupleElement(x.m, 4) as main_account,
        toDecimal128(tupleElement(x.m, 5), 16) as booked,
        toDecimal128(tupleElement(x.m, 6), 16) as allocated,
        toDecimal128(tupleElement(x.m, 7), 16) as after,
        tupleElement(x.m, 8) as runs,
        tupleElement(x.m, 9) as currency
    from (
        select arrayJoin([
            (2026, 2, 'ZZIT', 'ZZ6000', 1000, 0, 1000, emptyArrayString(), 'ZZC'),
            (2026, 2, 'ZZHR', 'ZZ6000', 400, 0, 400, emptyArrayString(), 'ZZC'),
            (2026, 2, 'ZZSA', 'ZZ4000', -5500, 0, -5500, emptyArrayString(), 'ZZC'),
            (2026, 3, 'ZZIT', 'ZZ6000', 1000, -1000, 0, ['ZZEY'], 'ZZC'),
            (2026, 3, 'ZZSA', 'ZZ6000', 0, 1000, 1000, ['ZZEY'], 'ZZC'),
            (2026, 3, 'ZZSA', 'ZZ4000', -6000, 0, -6000, emptyArrayString(), 'ZZC')]) as m
    ) as x
    where 'ZZEY' in (select name from {{ source('epm_staging', 'cost_allocation_runs') }})
),

-- every row of the entity but P1 2026: P2, P3 and anything outside the year
actual as (
    select fiscal_year, fiscal_period, member, main_account, booked, allocated, after, runs, currency
    from {{ ref('gold_cost_allocation_pnl') }}
    where scenario_id = 'ZZSC' and data_area_id = 'ZZE1'
      and not (fiscal_year = 2026 and fiscal_period = 1)
      and allocation_dimension in (
          select allocation_dimension from {{ source('epm_staging', 'cost_allocation_runs') }} where name = 'ZZEY'
      )
)

select fiscal_year, fiscal_period, member, main_account, booked, allocated, after, runs, currency, sum(side) as imbalance
from (
    select fiscal_year, fiscal_period, member, main_account, booked, allocated, after, runs, currency, 1 as side from expected
    union all
    select fiscal_year, fiscal_period, member, main_account, booked, allocated, after, runs, currency, -1 as side from actual
)
group by fiscal_year, fiscal_period, member, main_account, booked, allocated, after, runs, currency
having imbalance != 0
