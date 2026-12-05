-- The allocated P&L conserves money (konsol#269 option E, stage B). Per slice,
-- a (scenario, entity, year, period, allocation dimension) that has allocation
-- lines, the sum of `after` over every member and account is the sum of
-- `booked`: an allocation moves cost between members, it never creates or
-- destroys any, so the slice's P&L total is the same before and after. The
-- report shows this as its Total row (Σ After = Σ Booked); here it is asserted,
-- exact, no tolerance: the model carries Decimal(38,16) amounts and every run of
-- a slice nets to zero (assert_cost_allocation_conserved).
-- Rows returned are violations:
--   slice  Σ after != Σ booked: the lines of the slice do not net to zero, or a
--          line's key fell outside the model's rows (an account the scope dropped);
--   row    after != booked + allocated: the identity the column is defined by.
-- A row violation also moves its slice total, so a planted row flags twice.
-- The slice check cannot fire on a build of the shipped model while
-- assert_cost_allocation_conserved passes; it is the tripwire for a scope
-- change that drops an account the lines touch, and it fires on a seeded table.
with rows as (
    select * from {{ ref('gold_cost_allocation_pnl') }}
)

select
    scenario_id, data_area_id, fiscal_year, fiscal_period, allocation_dimension,
    '' as member, '' as main_account,
    'slice: sum(after) is not sum(booked), so its allocation lines do not net to zero' as problem,
    sum(booked) as expected, sum(after) as actual
from rows
group by scenario_id, data_area_id, fiscal_year, fiscal_period, allocation_dimension
having sum(after) != sum(booked)

union all

select
    scenario_id, data_area_id, fiscal_year, fiscal_period, allocation_dimension,
    member, main_account,
    'row: after is not booked + allocated' as problem,
    booked + allocated as expected, after as actual
from rows
where after != booked + allocated
