-- A (scenario, entity, year) is allocated on one dimension (konsol#269 option E,
-- stage C). gold_cost_allocation_pnl_fact holds one row set per allocation
-- dimension, each carrying the whole booked P&L of the slice projected onto that
-- dimension (booked IT 1,000 on the cost centre rows, and the same 1,000 again on
-- the department rows). A K.EPM read that names no dimension sums every row set,
-- so where a year's runs allocate on two dimensions it counts booked twice. This
-- names each such (scenario, entity, year) with its dimensions and the booked
-- total the fact would report, so the Dataset's owner can mark one dimension
-- required (konsol's Dataset Dimension `required`) or split the scenario.
-- Severity warn: the fact is right, the read needs a dimension; nothing is wrong
-- in the data, so a build is not failed.
{{ config(severity='warn') }}
select
    scenario_id,
    data_area_id,
    fiscal_year,
    arraySort(groupUniqArray(allocation_dimension)) as allocation_dimensions,
    sum(booked_amount) as booked_total
from {{ ref('gold_cost_allocation_pnl_fact') }}
group by scenario_id, data_area_id, fiscal_year
having uniqExact(allocation_dimension) > 1
