{{
    config(
        materialized='view',
        schema='gold'
    )
}}

{# The allocated P&L in the shape K.EPM reads (konsol#269 option E, stage C; option
   A under the standing rule). gold_cost_allocation_pnl keeps one `member` column
   and names its dimension in allocation_dimension; a K.EPM Dataset binds a
   dimension argument to a COLUMN of that name, so this view moves the member onto
   one column per budget dimension (get_budget_dimensions(), the set the lines were
   computed on): the row's own dimension carries the member ('' = Unassigned stays
   '', konsol#111), every other dimension column is NULL. So a read that binds
   department sees only the rows allocated on department, and nothing is summed
   across dimensions by accident. A slice whose dimension is not a budget
   dimension (assert_cost_allocation_dimension_declared names its run) has NULL on
   every dimension column. With zero budget dimensions the view has no dimension
   column and still compiles (the loop emits nothing).

   One row set per allocation dimension, each the whole booked P&L of its slice:
   a (scenario, entity, year) allocated on two dimensions holds booked twice, and
   a read that names no dimension would sum both.
   assert_cost_allocation_pnl_one_dimension_per_slice (warn) names such a slice;
   konsol's Dataset marks the dimension required so the read must name it.

   A view, not a table: it carries no number of its own, and
   assert_cost_allocation_pnl_fact_matches_table holds it to the table row for
   row. Types are the table's (Decimal(38,16) amounts, UInt16/UInt8 periods);
   if(cond, String, NULL) makes each dimension column Nullable(String). The
   amounts are named after konsol's Measures, booked_amount, allocated_amount
   and after_amount: a K.EPM flat or hierarchy read builds sum(<measure name>)
   over the Dataset's table, so the column must carry the Measure's name
   (#411 review B1). konsol's `allocated_pnl` Dataset reads it (scenario_id
   bound; no layer). #}

{%- set dims = get_budget_dimensions() %}

select
    scenario_id,
    data_area_id,
    fiscal_year,
    fiscal_period,
    main_account,
    currency,
    allocation_dimension,
    runs,
    {%- for d in dims %}
    if(allocation_dimension = '{{ d.name }}', member, NULL) as {{ d.name }},
    {%- endfor %}
    booked as booked_amount,
    allocated as allocated_amount,
    after as after_amount
from {{ ref('gold_cost_allocation_pnl') }}
