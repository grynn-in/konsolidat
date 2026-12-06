{# konsol#657 option A: the allocated P&L rolled up to a reporting hierarchy node ties to the fact at the
   leaves.

   At every leaf node (hierarchy_is_group = 0) of one hierarchy and dimension, the node model's
   booked_amount, allocated_amount and after_amount per (scenario, entity, year, period, account, currency)
   must equal the fact's over the rows whose allocation_dimension IS that dimension and whose member is that
   leaf. Per leaf, not summed over the leaves (gold_budget_at_hierarchy_node's test sums them): an amount
   moved from one leaf to another would pass a summed comparison. The fact here is gold_cost_allocation_pnl,
   which the view K.EPM reads flat (gold_cost_allocation_pnl_fact) mirrors row for row
   (assert_cost_allocation_pnl_fact_matches_table): so a leaf node reads the flat read's number.

   The expected side gates on the dimension as the model must: a slice allocated on another dimension that
   shares a member code with a leaf of this tree is not that leaf's. A model that joined on the member code
   alone would sum both slices at the leaf and fail here (fixture pnl_node_dimension_gated.sql: ZZSA on
   dim_cost_center 875 and on dim_department 300; the cost-centre node must read 875, the department node 300).
   Currency is in the key, so two currencies never meet in one comparison; the Unassigned member ('') reaches
   no node and is left out of both sides.

   konsolidat#220: a code may be a leaf in several dated tranches; a fact row matches only the leaf tranche
   whose window covers its period's end_date (declared calendar, epm_staging.fiscal_periods; an undeclared
   period drops out of both sides). Output aliases differ from the joined columns' names: ClickHouse strips
   the qualifier from the left table's columns in a join, so a same-named alias would shadow them. One row per
   mismatched key; error severity. Fixtures: dbt_project/test_fixtures/pnl_node_dimension_gated.sql,
   assert_cost_allocation_pnl_node_ties_to_fact.must_flag.sql. #}
{{ config(severity='error') }}

with leaves as (
    select hierarchy_name, dimension, member_code, member_effective_from, member_effective_to
    from {{ ref('gold_reporting_hierarchy') }}
    where is_group = 0
),

periods as (
    select
        toUInt16(fiscal_year) as fiscal_year,
        toUInt16(fiscal_period) as fiscal_period,
        max(end_date) as end_date
    from {{ source('epm_staging', 'fiscal_periods') }}
    group by fiscal_year, fiscal_period
),

fact_dated as (
    select
        f.scenario_id as scenario_id,
        f.data_area_id as data_area_id,
        f.fiscal_year as fiscal_year,
        f.fiscal_period as fiscal_period,
        f.main_account as main_account,
        f.currency as currency,
        f.allocation_dimension as allocation_dimension,
        f.member as member,
        f.booked as booked,
        f.allocated as allocated,
        f.after as after,
        p.end_date as period_end_date
    from {{ ref('gold_cost_allocation_pnl') }} as f
    inner join periods as p
        on p.fiscal_year = toUInt16(f.fiscal_year)
        and p.fiscal_period = toUInt16(f.fiscal_period)
    where f.member != ''
),

expected as (
    select
        l.hierarchy_name as hierarchy_name,
        l.dimension as dimension,
        l.member_code as leaf_code,
        fd.scenario_id as scenario_id,
        fd.data_area_id as data_area_id,
        fd.fiscal_year as fiscal_year,
        fd.fiscal_period as fiscal_period,
        fd.main_account as main_account,
        fd.currency as currency,
        sum(fd.booked) as booked,
        sum(fd.allocated) as allocated,
        sum(fd.after) as after
    from fact_dated as fd
    inner join leaves as l
        {# the gate the model must apply: the tree's dimension is the slice's #}
        on l.dimension = fd.allocation_dimension
        and l.member_code = fd.member
    where fd.period_end_date >= l.member_effective_from
      and fd.period_end_date <= l.member_effective_to
    group by
        l.hierarchy_name, l.dimension, l.member_code, fd.scenario_id, fd.data_area_id,
        fd.fiscal_year, fd.fiscal_period, fd.main_account, fd.currency
),

node as (
    select
        nm.hierarchy_name as node_hierarchy,
        nm.hierarchy_dimension as node_dimension,
        nm.hierarchy_member_code as node_leaf,
        nm.scenario_id as node_scenario,
        nm.data_area_id as node_entity,
        nm.fiscal_year as node_year,
        nm.fiscal_period as node_period,
        nm.main_account as node_account,
        nm.currency as node_currency,
        sum(nm.booked_amount) as node_booked,
        sum(nm.allocated_amount) as node_allocated,
        sum(nm.after_amount) as node_after
    from {{ ref('gold_cost_allocation_pnl_at_hierarchy_node') }} as nm
    where nm.hierarchy_is_group = 0
    group by
        node_hierarchy, node_dimension, node_leaf, node_scenario, node_entity,
        node_year, node_period, node_account, node_currency
)

select
    if(coalesce(e.hierarchy_name, '') != '', e.hierarchy_name, n.node_hierarchy) as hierarchy,
    if(coalesce(e.hierarchy_name, '') != '', e.dimension, n.node_dimension) as dimension_column,
    if(coalesce(e.hierarchy_name, '') != '', e.leaf_code, n.node_leaf) as leaf,
    if(coalesce(e.hierarchy_name, '') != '', e.scenario_id, n.node_scenario) as scenario,
    if(coalesce(e.hierarchy_name, '') != '', e.data_area_id, n.node_entity) as entity,
    if(coalesce(e.hierarchy_name, '') != '', e.fiscal_year, n.node_year) as key_year,
    if(coalesce(e.hierarchy_name, '') != '', e.fiscal_period, n.node_period) as key_period,
    if(coalesce(e.hierarchy_name, '') != '', e.main_account, n.node_account) as account,
    if(coalesce(e.hierarchy_name, '') != '', e.currency, n.node_currency) as row_currency,
    e.booked as fact_booked,
    n.node_booked as node_booked_amount,
    e.allocated as fact_allocated,
    n.node_allocated as node_allocated_amount,
    e.after as fact_after,
    n.node_after as node_after_amount,
    multiIf(
        coalesce(e.hierarchy_name, '') = '', 'node row with no fact rows at this leaf',
        coalesce(n.node_hierarchy, '') = '', 'fact rows with no node row at this leaf',
        'leaf node differs from the fact') as fault
from expected as e
full outer join node as n
    on e.hierarchy_name = n.node_hierarchy
    and e.dimension = n.node_dimension
    and e.leaf_code = n.node_leaf
    and e.scenario_id = n.node_scenario
    and e.data_area_id = n.node_entity
    and e.fiscal_year = n.node_year
    and e.fiscal_period = n.node_period
    and e.main_account = n.node_account
    and e.currency = n.node_currency
where coalesce(e.hierarchy_name, '') = ''
   or coalesce(n.node_hierarchy, '') = ''
   or abs(toFloat64(e.booked) - toFloat64(n.node_booked)) > {{ materiality_floor() }}
   or abs(toFloat64(e.allocated) - toFloat64(n.node_allocated)) > {{ materiality_floor() }}
   or abs(toFloat64(e.after) - toFloat64(n.node_after)) > {{ materiality_floor() }}
