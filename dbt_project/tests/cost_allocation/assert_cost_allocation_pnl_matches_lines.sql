-- The allocated P&L carries every allocation line, once (konsol#269 option E,
-- stage B). Per (scenario, entity, year, period, allocation dimension, member,
-- account), `allocated` in gold_cost_allocation_pnl is the sum of
-- gold_cost_allocation.amount on the same key (live and frozen lines, every
-- approved run), and `runs` is the sorted set of runs whose lines touch the key.
-- So a line on an account outside the model's scope, a line counted twice, a run
-- left out of `runs`, or a key the model holds twice (its grain) is named here.
-- Rows returned are violations, the two sides side by side:
--   model_allocated != line_amount   the amounts differ (0 on the model side: the
--                                    key is missing from the model);
--   model_runs != line_runs          the run list differs;
--   model_rows > 1                   the key is held twice (the model's grain).
-- UNION ALL + GROUP BY multiset diff, never EXCEPT: ClickHouse's analyzer prunes
-- the compared columns of an EXCEPT under count() (konsolidat#361), and a LEFT
-- JOIN would fill a missing side with 0 (join_use_nulls=0) and hide it. Exact
-- comparison: both tables carry Decimal(38,16).
with model_rows as (
    select
        scenario_id, data_area_id, fiscal_year, fiscal_period, allocation_dimension, member, main_account,
        allocated as m_allocated, toDecimal128(0, 16) as l_amount, runs as m_runs, '' as run, 1 as m_row
    from {{ ref('gold_cost_allocation_pnl') }}
),

line_rows as (
    select
        scenario_id, data_area_id, fiscal_year, fiscal_period, allocation_dimension, member, main_account,
        toDecimal128(0, 16) as m_allocated, amount as l_amount, emptyArrayString() as m_runs, run, 0 as m_row
    from {{ ref('gold_cost_allocation') }}
),

compared as (
    select
        scenario_id, data_area_id, fiscal_year, fiscal_period, allocation_dimension, member, main_account,
        sum(m_allocated) as model_allocated,
        sum(l_amount) as line_amount,
        max(m_runs) as model_runs,
        arraySort(groupUniqArrayIf(run, run != '')) as line_runs,
        sum(m_row) as model_rows
    from (
        select * from model_rows
        union all
        select * from line_rows
    )
    group by scenario_id, data_area_id, fiscal_year, fiscal_period, allocation_dimension, member, main_account
)

select
    scenario_id, data_area_id, fiscal_year, fiscal_period, allocation_dimension, member, main_account,
    model_allocated, line_amount, model_runs, line_runs, model_rows
from compared
where model_allocated != line_amount
   or model_runs != line_runs
   or model_rows > 1
