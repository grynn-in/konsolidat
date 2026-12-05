{# konsolidat#652 review, finding 1: the link ends that can cut an exit period's P&L, re-derived from the sources for the
   tests that judge the cut (assert_exit_journal_pnl_matches_treatment, assert_budget_exit_pnl_matches_treatment,
   assert_post_exit_pnl_carries_its_slices). The models read the cut from ownership_exits() (cut_date); these tests do
   not, so the two cannot share a mistake.

   One row per (consolidation_group g, entity e, ended_on): the end of an Ownership Period on a link of e's chain in g
   (epm_staging.consolidation_ancestry, matched on both nodes) that no other Ownership Period on the same node of that
   chain picks up the next day (effective_date <= ended_on + 1 and end_date > ended_on). An end that a successor
   Ownership Period or an owner-to-owner transfer continues does not take e out of the group, so it is not here; a
   method change or a lapsed declaration ends no link and is not here either. A caller keeps the ends inside the exit
   period's span and takes the latest.

   A macro returning a subquery, as declared_periods() is: used as `from {{ exit_cause_ends_from_sources() }} as ce`. #}
{% macro exit_cause_ends_from_sources() %}
    (
        with chain_rows as (
            select distinct
                a.consolidation_group as g, a.data_area_id as e,
                o.consolidation_group as node_group, o.data_area_id as node_entity,
                o.effective_date as row_from, o.end_date as row_to
            from {{ source('epm_staging', 'consolidation_ancestry') }} as a
            inner join {{ source('epm_staging', 'ownership_periods') }} as o
                on o.consolidation_group = a.link_group and o.data_area_id = a.link_data_area_id
                and o.owner_group = a.link_owner_group and o.owner_data_area_id = a.link_owner_data_area_id
            where a.consolidation_group != '' and a.data_area_id != ''
        ),

        continued_ends as (
            select c.g as g, c.e as e, c.node_group as node_group, c.node_entity as node_entity, c.row_to as row_to
            from chain_rows as c
            inner join chain_rows as s
                on s.g = c.g and s.e = c.e and s.node_group = c.node_group and s.node_entity = c.node_entity
            where s.row_from <= addDays(c.row_to, 1) and s.row_to > c.row_to
        )

        select g, e, row_to as ended_on
        from chain_rows
        where (g, e, node_group, node_entity, row_to) not in (
            select g, e, node_group, node_entity, row_to from continued_ends
        )
    )
{% endmacro %}
