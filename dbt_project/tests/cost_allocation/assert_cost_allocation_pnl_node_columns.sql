{# konsol#657 review (MAJOR 1): assert_hierarchy_node_columns for the allocated P&L rollup, in the allocation
   scope. The shared test (konsolidat#206) reads the reporting and scenarios node models; it cannot ref
   gold_cost_allocation_pnl_at_hierarchy_node, which is domain:allocation, an isolated scope every other build
   excludes (konsol build_command.isolated_excludes, assertion_run._not_applicable_checks): dbt drops a test
   when any parent is excluded, so one shared test would vanish from the reporting build, the full build and
   the close checks. This copy reads only the allocation model, so it runs with the allocation build and
   nowhere else (tests/test_hierarchy_node_tests_scope.py pins both lists with `dbt ls`).

   The rule is the shared test's: the node model names its dimension column hierarchy_dimension, selected
   from the leaf closure (lc) in a join whose other side has no column of that name here, but aliased all the
   same so a reader can select it by its plain name. One row when the column is missing. #}

{% set node_models = ['gold_cost_allocation_pnl_at_hierarchy_node'] %}
{# the ref below sits behind `execute`, so declare it for the DAG #}
-- depends_on: {{ ref('gold_cost_allocation_pnl_at_hierarchy_node') }}

{% set missing = [] %}
{% if execute %}
    {% for m in node_models %}
        {% set cols = adapter.get_columns_in_relation(ref(m)) | map(attribute='name') | list %}
        {% if 'hierarchy_dimension' not in cols %}
            {% do missing.append(m) %}
        {% endif %}
    {% endfor %}
{% endif %}

{% if missing %}
    {% for m in missing %}
select '{{ m }}' as model_name
        {% if not loop.last %}union all{% endif %}
    {% endfor %}
{% else %}
select '' as model_name where 0
{% endif %}
