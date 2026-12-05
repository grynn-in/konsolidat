{# konsol#657 review (MINOR 2): allocation members the default tree does not hold are reported, not rejected
   (konsol#111 B: an undeclared value is reported, never promoted and never refused).

   gold_cost_allocation_pnl_at_hierarchy_node rolls a fact row up only where a leaf tranche of a hierarchy on
   the row's allocation_dimension covers the row's member in the row's period. A member no leaf covers, and
   the Unassigned member (''), reach no node: a group node is then short of them with nothing to show it.
   This names them, one row per (default hierarchy, dimension, member, scenario, entity, year, period), for
   every dimension that has a default published hierarchy (gold_reporting_hierarchy.is_default = 1); a
   dimension with no default tree is nobody's concern here. Warn severity: the rollup is right as far as it
   goes, and the fix is a member in the tree or an allocation driver that names a member. Mirrors
   gold_unassigned_hierarchy_members (the trial balance's report) in shape: declared periods, leaf tranches
   covering the period's end_date, left anti join.
   Fixtures: assert_cost_allocation_pnl_member_not_in_tree.sql, its .must_flag. #}
{{ config(severity='warn') }}

with periods as (
    select
        toUInt16(fiscal_year) as fiscal_year,
        toUInt16(fiscal_period) as fiscal_period,
        max(end_date) as end_date
    from {{ source('epm_staging', 'fiscal_periods') }}
    group by fiscal_year, fiscal_period
),

members as (
    select
        f.scenario_id as scenario_id,
        f.data_area_id as data_area_id,
        toUInt16(f.fiscal_year) as fiscal_year,
        toUInt16(f.fiscal_period) as fiscal_period,
        f.allocation_dimension as allocation_dimension,
        f.member as member,
        p.end_date as period_end_date
    from (
        select distinct scenario_id, data_area_id, fiscal_year, fiscal_period, allocation_dimension, member
        from {{ ref('gold_cost_allocation_pnl') }}
    ) as f
    inner join periods as p
        on p.fiscal_year = toUInt16(f.fiscal_year)
        and p.fiscal_period = toUInt16(f.fiscal_period)
),

default_hierarchies as (
    select hierarchy_name, dimension
    from {{ ref('gold_reporting_hierarchy') }}
    where is_default = 1
    group by hierarchy_name, dimension
),

leaves as (
    select h.hierarchy_name, h.dimension, h.member_code, h.member_effective_from, h.member_effective_to
    from {{ ref('gold_reporting_hierarchy') }} as h
    inner join default_hierarchies as d
        on d.hierarchy_name = h.hierarchy_name
        and d.dimension = h.dimension
    where h.is_group = 0
),

covered as (
    select distinct
        l.hierarchy_name as hierarchy_name,
        m.allocation_dimension as allocation_dimension,
        m.member as member,
        m.scenario_id as scenario_id,
        m.data_area_id as data_area_id,
        m.fiscal_year as fiscal_year,
        m.fiscal_period as fiscal_period
    from members as m
    inner join leaves as l
        on l.dimension = m.allocation_dimension
        and l.member_code = m.member
    where m.period_end_date >= l.member_effective_from
      and m.period_end_date <= l.member_effective_to
)

select
    d.hierarchy_name as default_hierarchy_name,
    m.allocation_dimension as allocation_dimension,
    if(m.member = '', 'Unassigned', m.member) as member,
    m.scenario_id as scenario_id,
    m.data_area_id as data_area_id,
    m.fiscal_year as fiscal_year,
    m.fiscal_period as fiscal_period,
    'allocation member is no leaf of the default hierarchy in this period; its amounts reach no node' as fault
from members as m
inner join default_hierarchies as d
    on d.dimension = m.allocation_dimension
left anti join covered as c
    on c.hierarchy_name = d.hierarchy_name
    and c.allocation_dimension = m.allocation_dimension
    and c.member = m.member
    and c.scenario_id = m.scenario_id
    and c.data_area_id = m.data_area_id
    and c.fiscal_year = m.fiscal_year
    and c.fiscal_period = m.fiscal_period
