{# konsol#657 review (MAJOR 1): assert_hierarchy_node_period_declared for the allocated P&L rollup, in the
   allocation scope. The shared test (konsolidat#189 PR3) reads the reporting and scenarios node models; it
   cannot ref gold_cost_allocation_pnl_at_hierarchy_node, which is domain:allocation, an isolated scope every
   other build excludes: dbt drops a test when any parent is excluded, so one shared test would vanish from
   the reporting build, the full build and the close checks. This copy reads only the allocation model
   (tests/test_hierarchy_node_tests_scope.py pins both lists with `dbt ls`).

   The rule is the shared test's: every period the rollup carries is a period konsol's fiscal calendar
   declares (epm_staging.fiscal_periods). The model inner-joins the declared periods, so a row it builds is
   declared by construction and this is a regression pin: it fails only when a change lets an undeclared
   period through (a LEFT JOIN, a coalesce, a guessed date). Its must_flag fixture seeds the node table
   directly to prove it can. One row per (fiscal_year, fiscal_period) the rollup carries and the calendar
   does not declare. Fixtures: pnl_node_dimension_gated.sql (pass),
   assert_cost_allocation_pnl_node_period_declared.must_flag.sql. #}
select
    'gold_cost_allocation_pnl_at_hierarchy_node' as model,
    n.fiscal_year as fiscal_year,
    n.fiscal_period as fiscal_period,
    count() as n_rows,
    'period not declared in epm_staging.fiscal_periods' as fault
from (
    select toUInt16(fiscal_year) as fiscal_year, toUInt16(fiscal_period) as fiscal_period
    from {{ ref('gold_cost_allocation_pnl_at_hierarchy_node') }}
) as n
where (n.fiscal_year, n.fiscal_period) not in (
    select dp.fiscal_year, dp.fiscal_period
    from {{ declared_periods() }} as dp
)
group by n.fiscal_year, n.fiscal_period
