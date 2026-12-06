{# konsol#657 review (MINOR 1): a group node of the allocated P&L rollup holds its leaves AS THE TREE STOOD in
   each period. On the fixture pnl_node_group_move.sql (hierarchy ZZH_MV over the fixture's dimension, scenario ZZSC,
   entity ZZE1, account ZZ6000, currency ZZC): leaf ZZ_ML sits under group ZZ_MG1 to 2026-06-30 and under
   ZZ_MG2 from 2026-07-01, both under ZZ_MROOT; the fact holds after 100 in FY2026 P6 and 200 in P7. So:
     P6: ZZ_ML 100, ZZ_MG1 100, ZZ_MROOT 100, and no ZZ_MG2 row;
     P7: ZZ_ML 200, ZZ_MG2 200, ZZ_MROOT 200, and no ZZ_MG1 row.
   The node rows must be exactly these: one row per missing or wrong node, one per unexpected node. A model
   without the closure's valid_from / valid_to filter joins ZZ_ML to both groups in both periods (ZZ_MG2 100
   in P6, ZZ_MG1 200 in P7) and fails here; so does one without the leaf tranche filter.

   Without hierarchy ZZH_MV in gold_reporting_hierarchy (a site that did not load the fixture) there is nothing to check and no rows:
   the allocation build runs every allocation test on every site, so it must not flag the fixture's nodes as
   missing there. Fixtures: pnl_node_group_move.sql, assert_cost_allocation_pnl_node_group_as_of.must_flag.sql. #}
{{ config(severity='error') }}

with actual as (
    select
        hierarchy_member_code as code,
        toInt32(fiscal_period) as fp,
        toFloat64(sum(after_amount)) as amount,
        toUInt8(1) as hit
    from {{ ref('gold_cost_allocation_pnl_at_hierarchy_node') }}
    where hierarchy_name = 'ZZH_MV'
      and scenario_id = 'ZZSC'
      and data_area_id = 'ZZE1'
      and main_account = 'ZZ6000'
      and toInt32(fiscal_year) = 2026
    group by code, fp
),

expected as (
    select 'ZZ_ML' as code, toInt32(6) as fp, toFloat64(100) as amount, toUInt8(1) as hit
    union all select 'ZZ_MG1', 6, 100, 1
    union all select 'ZZ_MROOT', 6, 100, 1
    union all select 'ZZ_ML', 7, 200, 1
    union all select 'ZZ_MG2', 7, 200, 1
    union all select 'ZZ_MROOT', 7, 200, 1
),

present as (
    {# the fixture tree, not the rollup: a model that emits no ZZH_MV rows must
       fail here (re-review m2), not pass as "fixture not loaded" #}
    select count() as n from {{ ref('gold_reporting_hierarchy') }} where hierarchy_name = 'ZZH_MV'
)

select
    if(e.hit = 1, e.code, a.code) as node,
    if(e.hit = 1, e.fp, a.fp) as fiscal_period,
    e.amount as expected_after,
    a.amount as actual_after,
    multiIf(e.hit = 0, 'unexpected node', a.hit = 0, 'node missing', 'node differs') as fault
from expected as e
full outer join actual as a
    on a.code = e.code and a.fp = e.fp
where (select n from present) > 0
  and (e.hit = 0 or a.hit = 0 or abs(e.amount - a.amount) > {{ materiality_floor() }})
