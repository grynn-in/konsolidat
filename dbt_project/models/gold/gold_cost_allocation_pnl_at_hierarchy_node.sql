{{
    config(
        engine=cluster_engine('MergeTree()'),
        order_by='(hierarchy_name, hierarchy_member_code, scenario_id, data_area_id, fiscal_year, fiscal_period, main_account, currency)',
        cluster=cluster_name()
    )
}}

{# The allocated P&L rolled up to reporting hierarchy nodes (konsol#657 option A; decided 5 Dec 2026 under
   Deepak Pai's standing rule, product / configurable / not opinionated, not his own pick). konsol's
   `allocated_pnl` hierarchy read (HIERARCHY_SCENARIO_CONFIG) reads this table as the budget read reads
   gold_budget_at_hierarchy_node: a leaf node reads the flat read's number for that member, a group node the
   sum of its leaves.

   Source: gold_cost_allocation_pnl, one row per (scenario, entity, year, period, allocation_dimension,
   member, account). The fact view K.EPM reads flat, gold_cost_allocation_pnl_fact, is that table row for
   row (assert_cost_allocation_pnl_fact_matches_table) with the member moved onto the column named after
   its dimension; the table already carries the dimension's NAME in allocation_dimension and the member in
   one column, which is the long form the hierarchy join wants, so no unpivot macro is needed.

   The join is gated on the dimension: a row joins the leaf closure only where the hierarchy's dimension IS
   the row's allocation_dimension (lc.hierarchy_dimension = p.allocation_dimension) and the leaf code is the
   row's member. So a slice allocated on dim_department never lands on a node of a cost-centre tree, even
   when the two dimensions share a member code (fixture pnl_node_dimension_gated.sql), and a row with no
   member ('' = Unassigned, konsol#111) reaches no node, as in the budget rollup.

   Grain kept whole: every grain column of the fact, currency included, is carried and grouped by, so two
   currencies never sum at a node (gold_budget_at_hierarchy_node, konsol#348 S3 B11). scenario_id is
   carried: the table holds the actual and the budget runs side by side and konsol's read must name one
   (it refuses a blank scenario_id, as the flat read does). No layer and no cycle: the fact has neither.

   konsolidat#220: the tree is resolved per period. A row joins only the leaf tranche and the closure rows
   whose windows cover its period's end_date in the declared calendar (epm_staging.fiscal_periods); a period
   the calendar does not declare drops out (inner join), as in the other node models; the pin is
   assert_hierarchy_node_period_declared, the guard is upstream where the row is kept.

   Dimension columns: one per budget dimension, as the fact view carries them, so a konsol read that
   names a declared dimension of the Dataset finds its column. The hierarchy's own axis is '' at a node (the
   node stands for its members, as in the budget rollup) and every other dimension NULL (the fact row has
   NULL there). konsol refuses the axis given as a filter beside a node, so '' is never compared. With zero
   budget dimensions the loop emits nothing and the model still compiles.

   Tests, all in the allocation scope (tests/cost_allocation/; the shared node tests cannot ref an isolated
   model without leaving every other build, konsol#657 review MAJOR 1): assert_cost_allocation_pnl_node_ties_to_fact
   (ERROR) holds every leaf to the fact per (scenario, entity, year, period, account, currency) on all three
   amounts; assert_cost_allocation_pnl_node_group_as_of pins a group node to the tree as it stood in the
   period (a leaf moved mid-year); assert_cost_allocation_pnl_node_columns and
   assert_cost_allocation_pnl_node_period_declared are the shared pins' copies;
   assert_cost_allocation_pnl_member_not_in_tree (WARN) names the allocation members the default tree does
   not hold, which reach no node.
   Domain allocation (dbt_project.yml, konsol's Build Model), an isolated scope every other build excludes:
   a Cost Allocation Run approval rebuilds it with the fact, and after any other completed build (the
   reporting build a Reporting Hierarchy publish requests included) konsol's K10 follow-up requests the
   allocation build when the site has an approved run (konsol tasks.py), so the rollup follows the tree. A wildcard entity read over this table is refused by konsol when the cell
   spans two currencies (konsol#657 review MAJOR 3). #}

{%- set dims = get_budget_dimensions() %}

with pnl as (
    select
        scenario_id,
        data_area_id,
        fiscal_year,
        fiscal_period,
        main_account,
        currency,
        allocation_dimension,
        member,
        booked,
        allocated,
        after
    from {{ ref('gold_cost_allocation_pnl') }}
    {# the Unassigned member is no node of any tree #}
    where member != ''
),

periods as (
    select
        toUInt16(fiscal_year) as fiscal_year,
        toUInt16(fiscal_period) as fiscal_period,
        max(end_date) as end_date
    from {{ source('epm_staging', 'fiscal_periods') }}
    group by fiscal_year, fiscal_period
),

pnl_dated as (
    select
        p.*,
        {# inner join: a period the calendar does not declare drops out, as in every node model #}
        d.end_date as period_end_date
    from pnl as p
    inner join periods as d
        on d.fiscal_year = toUInt16(p.fiscal_year)
        and d.fiscal_period = toUInt16(p.fiscal_period)
),

leaf_closure as (
    select
        c.hierarchy_name,
        c.dimension as hierarchy_dimension,
        c.ancestor_member_code as hierarchy_member_code,
        c.ancestor_level as hierarchy_level,
        c.ancestor_is_group as hierarchy_is_group,
        c.ancestor_label as hierarchy_member_label,
        c.descendant_member_code,
        c.valid_from,
        c.valid_to,
        leaf.member_effective_from as leaf_effective_from,
        leaf.member_effective_to as leaf_effective_to
    from {{ ref('gold_reporting_hierarchy_closure') }} as c
    inner join {{ ref('gold_reporting_hierarchy') }} as leaf
        on leaf.hierarchy_name = c.hierarchy_name
        and leaf.dimension = c.dimension
        and leaf.member_code = c.descendant_member_code
        and leaf.is_group = 0
)

select
    lc.hierarchy_name,
    lc.hierarchy_dimension as hierarchy_dimension,
    lc.hierarchy_member_code,
    lc.hierarchy_member_label,
    lc.hierarchy_level,
    lc.hierarchy_is_group,
    p.scenario_id,
    p.data_area_id,
    p.fiscal_year,
    p.fiscal_period,
    p.main_account,
    p.currency,
    p.allocation_dimension,
    {%- for d in dims %}
    if(lc.hierarchy_dimension = '{{ d.name }}', '', NULL) as {{ d.name }},
    {%- endfor %}
    sum(p.booked) as booked_amount,
    sum(p.allocated) as allocated_amount,
    sum(p.after) as after_amount
from pnl_dated as p
inner join leaf_closure as lc
    {# the gate: the tree's dimension is the slice's, then the leaf is the member #}
    on lc.hierarchy_dimension = p.allocation_dimension
    and lc.descendant_member_code = p.member
{# the leaf tranche and the closure link that hold on the period's end_date #}
where p.period_end_date >= lc.leaf_effective_from
  and p.period_end_date <= lc.leaf_effective_to
  and p.period_end_date >= lc.valid_from
  and p.period_end_date <= lc.valid_to
group by
    lc.hierarchy_name,
    lc.hierarchy_dimension,
    lc.hierarchy_member_code,
    lc.hierarchy_member_label,
    lc.hierarchy_level,
    lc.hierarchy_is_group,
    p.scenario_id,
    p.data_area_id,
    p.fiscal_year,
    p.fiscal_period,
    p.main_account,
    p.currency,
    p.allocation_dimension
    {%- for d in dims %},
    if(lc.hierarchy_dimension = '{{ d.name }}', '', NULL)
    {%- endfor %}
