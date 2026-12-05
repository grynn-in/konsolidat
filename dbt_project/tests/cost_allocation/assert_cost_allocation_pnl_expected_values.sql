-- The worked example's allocated P&L is asserted, value by value (konsol#269
-- option E, stage B). Conservation and line coverage hold for any model that
-- sums the right columns; only the numbers show that booked is the trial
-- balance projected onto the run's dimension, that allocated lands where the
-- coefficients send it, that a P&L account no run touches passes through with
-- allocated 0 and runs [], that a balance-sheet account the lines do not touch
-- is left out, that a blank member ('' = Unassigned, konsol#111) is a row of its
-- own, and that every row carries the entity's currency, the rows with no trial
-- balance line included. The values belong to fixture run ZZEP (Step-Down,
-- Sender's Own Accounts, the worked example of macros/cost_allocation.sql):
--   pools on ZZ6000: IT 1,000, HR 400, Unassigned 10; IT -> HR .2, Sales .5, Ops .3;
--   HR passes IT's 200 on as Sales 125 / Ops 75 and its own 400 as 250 / 150.
--   On ZZ6000: IT 1,000 - 1,000 = 0; HR 400 - 400 = 0; Sales 0 + 875; Ops 0 + 525;
--   Unassigned 10, untouched. ZZ4000 (revenue, P&L): Sales -5,000, untouched.
--   ZZ1000 (balance sheet, untouched): no row.
-- The names are fixture data, so the test is enabled only under the fixture gate
-- (var fixture_only_tests, which scripts/fixture_gate.py passes to a fixture that
-- names the test); on a real site it does not exist, so a run named ZZEP there
-- cannot fail it. UNION ALL + GROUP BY multiset diff of the whole row, never
-- EXCEPT (konsolidat#361) and no join (join_use_nulls=0 would fill a missing side
-- with 0). Rows returned are violations: imbalance +1 is an expected row the model
-- lacks, -1 a model row not expected; a wrong value shows as one of each.
{{ config(enabled=var('fixture_only_tests', false)) }}
with expected as (
    select
        tupleElement(x.m, 1) as member,
        tupleElement(x.m, 2) as main_account,
        toDecimal128(tupleElement(x.m, 3), 16) as booked,
        toDecimal128(tupleElement(x.m, 4), 16) as allocated,
        toDecimal128(tupleElement(x.m, 5), 16) as after,
        tupleElement(x.m, 6) as runs,
        tupleElement(x.m, 7) as currency
    from (
        select arrayJoin([
            ('ZZIT', 'ZZ6000', 1000, -1000, 0, ['ZZEP'], 'ZZC'),
            ('ZZHR', 'ZZ6000', 400, -400, 0, ['ZZEP'], 'ZZC'),
            ('ZZSA', 'ZZ6000', 0, 875, 875, ['ZZEP'], 'ZZC'),
            ('ZZOP', 'ZZ6000', 0, 525, 525, ['ZZEP'], 'ZZC'),
            ('ZZSA', 'ZZ4000', -5000, 0, -5000, emptyArrayString(), 'ZZC'),
            ('', 'ZZ6000', 10, 0, 10, emptyArrayString(), 'ZZC')]) as m
    ) as x
    where 'ZZEP' in (select name from {{ source('epm_staging', 'cost_allocation_runs') }})
),

actual as (
    select member, main_account, booked, allocated, after, runs, currency
    from {{ ref('gold_cost_allocation_pnl') }}
    where scenario_id = 'ZZSC' and data_area_id = 'ZZE1'
      and fiscal_year = 2026 and fiscal_period = 1
      and allocation_dimension in (
          select allocation_dimension from {{ source('epm_staging', 'cost_allocation_runs') }} where name = 'ZZEP'
      )
)

select member, main_account, booked, allocated, after, runs, currency, sum(side) as imbalance
from (
    select member, main_account, booked, allocated, after, runs, currency, 1 as side from expected
    union all
    select member, main_account, booked, allocated, after, runs, currency, -1 as side from actual
)
group by member, main_account, booked, allocated, after, runs, currency
having imbalance != 0
