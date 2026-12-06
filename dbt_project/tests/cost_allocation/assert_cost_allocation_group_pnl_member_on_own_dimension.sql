-- The group view's member sits on the column of its own dimension, and nowhere
-- else (konsol#269 option E, final stage; the stage C shape). A K.EPM read
-- binds a dimension argument to a COLUMN named after the dimension, so
-- gold_cost_allocation_group_pnl carries, besides `member` and
-- `allocation_dimension`, one column per budget dimension
-- (get_budget_dimensions()): the row's own dimension carries the member ('' =
-- Unassigned stays ''), every other dimension column is NULL, and a row whose
-- dimension the site has not declared In Budget has NULL on all of them
-- (assert_cost_allocation_dimension_declared names its run). A member on a
-- second column, or on the wrong one, would let a read that binds department
-- count a cost-centre row.
-- Per row: columns_set is the number of dimension columns that are not NULL,
-- declared is whether allocation_dimension is a budget dimension; columns_set
-- must equal declared, and when declared the own column must equal member. The
-- columns are rendered from the site's declaration, so no dimension is named
-- here; with none declared both sides are 0 and NULL and the test compiles.
-- Rows returned are violations.
-- Fixtures: dbt_project/test_fixtures/assert_cost_allocation_group_pnl_*.sql.
{{ config(severity='error') }}
{%- set dims = get_budget_dimensions() %}

select
    consolidation_group,
    scenario_id,
    data_area_id,
    fiscal_year,
    fiscal_period,
    allocation_dimension,
    member,
    main_account,
    toUInt8(0{% for d in dims %} + isNotNull({{ d.name }}){% endfor %}) as columns_set,
    {%- if dims | length > 0 %}
    multiIf(
    {%- for d in dims %}
        allocation_dimension = '{{ d.name }}', {{ d.name }},
    {%- endfor %}
        cast(NULL as Nullable(String))) as own_member,
    {%- else %}
    cast(NULL as Nullable(String)) as own_member,
    {%- endif %}
    toUInt8(has(
        cast([{% for d in dims %}'{{ d.name }}'{% if not loop.last %}, {% endif %}{% endfor %}] as Array(String)),
        allocation_dimension)) as declared
from {{ ref('gold_cost_allocation_group_pnl') }}
where columns_set != declared
   or (declared = 1 and ifNull(own_member, '<null>') != member)
