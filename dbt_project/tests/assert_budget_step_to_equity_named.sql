{{ config(severity='warn') }}

{# konsol#552 step 1. Decision: Deepak Pai, 18 Nov 2026 C (Follow ownership). Handling of this case is decided under the
   standing rule on 5 Dec 2026 (not Deepak's own pick): do not build it in step 1; name it here.

   A step from full or proportional to equity (a Business Disposal that keeps a retained interest, a method change) is
   not an exit event: macros/ownership_exits.sql counts equity as live, so gold_budget_ownership_exits has no row for it
   and the budget exit layer posts no journal. consolidation_core then drops the entity from the budget in and after the
   step period (it excludes equity and none), but the balance sheet, CTA and NCI the budget carried for the entity before the
   step stay in gold_fully_consolidated_budget, never derecognised. Nothing else warns.

   One row per (group, entity, fiscal_year, fiscal_period) where gold_budget_entity_ownership has, for the same group and
   entity, a complete chain with consolidation_method full or proportional in the previous period and a complete chain
   with consolidation_method equity in this one, and the year is the year of an approved Budget Cycle
   (epm_staging.budget_cycles holds submitted Cycles only; any scenario; the same year test as
   assert_budget_rows_after_exit_named). Any group, any budget_exit_treatment.

   Out of scope for step 1; follow-up: konsol#660.

   Fixtures: dbt_project/test_fixtures/assert_budget_step_to_equity_named.must_flag.sql (flags 2) and
   assert_budget_step_to_equity_named.sql (steps that must not be named, passes). #}
with cycle_years as (
    select distinct toUInt16(fiscal_year) as fiscal_year
    from {{ source('epm_staging', 'budget_cycles') }}
),

ordered as (
    select
        consolidation_group,
        data_area_id,
        toUInt16(fiscal_year) as fiscal_year,
        toUInt16(fiscal_period) as fiscal_period,
        has_complete_chain,
        consolidation_method,
        lagInFrame(has_complete_chain, 1, toUInt8(0)) over w as prev_complete,
        lagInFrame(consolidation_method, 1, '') over w as prev_method
    from {{ ref('gold_budget_entity_ownership') }}
    window w as (
        partition by consolidation_group, data_area_id
        order by fiscal_year, fiscal_period
        rows between unbounded preceding and current row
    )
)

select
    consolidation_group,
    data_area_id,
    fiscal_year,
    fiscal_period,
    prev_method as method_before,
    concat(
        'group ', consolidation_group, ', entity ', data_area_id, ', FY', toString(fiscal_year), ' P',
        toString(fiscal_period), ': ownership method steps from ', prev_method, ' to equity inside a year with an approved ',
        'Budget Cycle. The budget does not derecognise what it carried for the entity (balance sheet, CTA, NCI) and ',
        'nothing is posted; follow-up konsol#660.'
    ) as message
from ordered
where has_complete_chain = 1
  and prev_complete = 1
  and consolidation_method = 'equity'
  and prev_method in ('full', 'proportional')
  and fiscal_year in (select fiscal_year from cycle_years)
order by consolidation_group, data_area_id, fiscal_year, fiscal_period
