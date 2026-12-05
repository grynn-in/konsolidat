-- The allocated P&L fact is its table, row for row (konsol#269 option E,
-- stage C). gold_cost_allocation_pnl_fact is the K.EPM shape of
-- gold_cost_allocation_pnl: the same key, currency, amounts and runs, with the
-- table's `member` moved onto one column per budget dimension, the row's own
-- allocation_dimension, and NULL on every other dimension column, and the
-- amounts named after konsol's Measures (booked_amount, allocated_amount,
-- after_amount: a K.EPM read builds sum(<measure name>)). So the fact must hold
-- exactly the table's rows, with
--   own_member    the fact's column named by allocation_dimension = the table's
--                 member ('' = Unassigned stays ''); NULL on both sides when the
--                 dimension is not a budget dimension of the site;
--   members_set   the number of dimension columns that are not NULL: 1 when the
--                 dimension is declared, 0 when it is not. A member written on a
--                 second column, or on the wrong one, changes it.
-- Rows returned are violations: imbalance +1 is a table row the fact lacks (or
-- holds with a different value), -1 a fact row the table does not hold; a wrong
-- value shows as one of each. UNION ALL + GROUP BY multiset diff over the whole
-- row, never EXCEPT: ClickHouse's analyzer prunes the compared columns of an
-- EXCEPT under count() (konsolidat#361); and no join (join_use_nulls=0 would fill
-- a missing side with 0 and hide it). The dimension columns are rendered from
-- get_budget_dimensions(), so no dimension is named here; with none declared
-- both sides carry NULL and 0, and the test still compiles.
{%- set dims = get_budget_dimensions() %}

with table_rows as (
    select
        scenario_id, data_area_id, fiscal_year, fiscal_period, allocation_dimension, main_account, currency,
        toUInt8(has(
            cast([{% for d in dims %}'{{ d.name }}'{% if not loop.last %}, {% endif %}{% endfor %}] as Array(String)),
            allocation_dimension)) as members_set,
        if(members_set = 1, cast(member as Nullable(String)), cast(NULL as Nullable(String))) as own_member,
        booked as booked_amount, allocated as allocated_amount, after as after_amount, runs,
        1 as side
    from {{ ref('gold_cost_allocation_pnl') }}
),

fact_rows as (
    select
        scenario_id, data_area_id, fiscal_year, fiscal_period, allocation_dimension, main_account, currency,
        toUInt8(0{% for d in dims %} + isNotNull({{ d.name }}){% endfor %}) as members_set,
        {%- if dims | length > 0 %}
        multiIf(
        {%- for d in dims %}
            allocation_dimension = '{{ d.name }}', {{ d.name }},
        {%- endfor %}
            cast(NULL as Nullable(String))) as own_member,
        {%- else %}
        cast(NULL as Nullable(String)) as own_member,
        {%- endif %}
        booked_amount, allocated_amount, after_amount, runs,
        -1 as side
    from {{ ref('gold_cost_allocation_pnl_fact') }}
)

select
    scenario_id, data_area_id, fiscal_year, fiscal_period, allocation_dimension, main_account, currency,
    own_member, members_set, booked_amount, allocated_amount, after_amount, runs,
    sum(side) as imbalance
from (
    select
        scenario_id, data_area_id, fiscal_year, fiscal_period, allocation_dimension, main_account, currency,
        own_member, members_set, booked_amount, allocated_amount, after_amount, runs, side
    from table_rows
    union all
    select
        scenario_id, data_area_id, fiscal_year, fiscal_period, allocation_dimension, main_account, currency,
        own_member, members_set, booked_amount, allocated_amount, after_amount, runs, side
    from fact_rows
)
group by
    scenario_id, data_area_id, fiscal_year, fiscal_period, allocation_dimension, main_account, currency,
    own_member, members_set, booked_amount, allocated_amount, after_amount, runs
having imbalance != 0
