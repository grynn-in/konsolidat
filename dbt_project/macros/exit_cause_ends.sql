{# konsolidat#652 review, finding 1: the link ends that can cut an exit period's P&L, re-derived from the sources for the
   tests that judge the cut (assert_exit_journal_pnl_matches_treatment, assert_budget_exit_pnl_matches_treatment,
   assert_post_exit_pnl_carries_its_slices). The models read the cut from ownership_exits() (cut_date); these tests do
   not, so the two cannot share a mistake.

   One row per (consolidation_group g, entity e, path_id, ended_on): the end of an Ownership Period on a link of e's
   chain in g (epm_staging.consolidation_ancestry, matched on both nodes; path_id is the path the link is on) that no
   other Ownership Period on the same node of that chain picks up the next day (effective_date <= ended_on + 1 and
   end_date > ended_on). An end that a successor Ownership Period or an owner-to-owner transfer continues does not
   take e out of the group, so it is not here; a method change or a lapsed declaration ends no link and is not here
   either. One exception (konsolidat#310 K2.4 review, finding 1): the end of a node above e on the date of that node's
   Business Disposal that kept a stake at 'equity' is kept although the stake's successor continues it, because e steps
   to equity there and that step is its exit (K2.4d), as long as every link below that node on the path is held on the
   disposal date (re-review, finding 2: an end on a path e has left cuts nothing). Actuals only: include_retained_steps=false (the budget, which takes
   no step to equity before konsol#660 B1; K2.4 re-review, finding 1) leaves that exception out. A caller keeps the ends in the exit's window, takes the earliest on each path (the first end breaks a path)
   and the latest of those across paths (e leaves when its last path breaks): exit_cuts_from_sources() below.

   konsol#660 B1, task T1: include_disposals=true (the budget, which has no disposal journal) also keeps the end of e's
   own node on the date of a Business Disposal of e in that node's group, a stake kept or not: the stake's successor
   continues the link but does not keep e consolidated, so that end cuts e's exit.

   A macro returning a subquery, as declared_periods() is: used as `from {{ exit_cause_ends_from_sources() }} as ce`. #}
{% macro exit_cause_ends_from_sources(include_retained_steps=true, include_disposals=false) %}
    (
        with chain_rows as (
            select distinct
                a.consolidation_group as g, a.data_area_id as e, a.path_id as path_id,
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

{%- if include_retained_steps %},

        {# K2.4 re-review, finding 2: (g, e, path, node, date) where the node above e was sold on that date keeping an
           'equity' stake while a link below it on the path was not held: an Ownership Period of the link (same owner)
           covering the date at a method other than 'none'; a link with no Ownership Period at all counts as held, as in
           assert_disposal_accounts_declared. e had left that path, so the disposal does not cut e's exit. #}
        retained_dead_paths as (
            select g, e, path_id, node_group, node_entity, on_date
            from (
                select up.consolidation_group as g, up.data_area_id as e, up.path_id as path_id,
                    up.link_group as node_group, up.link_data_area_id as node_entity, d.disposal_date as on_date,
                    lo.link_group as lo_group, lo.link_data_area_id as lo_entity,
                    lo.link_owner_group as lo_owner_group, lo.link_owner_data_area_id as lo_owner_entity,
                    countIf(p.data_area_id != '') as n_rows,
                    countIf(p.data_area_id != '' and p.effective_date <= d.disposal_date
                            and p.end_date >= d.disposal_date and p.consolidation_method != 'none') as n_held
                from {{ source('epm_staging', 'consolidation_ancestry') }} as up
                inner join {{ source('epm_staging', 'business_disposals') }} as d
                    on d.consolidation_group = up.link_group and d.disposed_entity = up.link_data_area_id
                inner join {{ source('epm_staging', 'consolidation_ancestry') }} as lo
                    on lo.consolidation_group = up.consolidation_group and lo.data_area_id = up.data_area_id
                    and lo.path_id = up.path_id
                left join {{ source('epm_staging', 'ownership_periods') }} as p
                    on p.consolidation_group = lo.link_group and p.data_area_id = lo.link_data_area_id
                    and p.owner_group = lo.link_owner_group and p.owner_data_area_id = lo.link_owner_data_area_id
                where up.consolidation_group != '' and up.data_area_id != ''
                  and up.link_data_area_id != up.data_area_id
                  and lo.link_depth > up.link_depth
                  and d.retained_interest_method = 'equity' and toFloat64(d.retained_interest_pct) > 0.0
                group by g, e, path_id, node_group, node_entity, on_date,
                         lo_group, lo_entity, lo_owner_group, lo_owner_entity
            )
            where n_rows > 0 and n_held = 0
        )
{%- endif %}

        select g, e, path_id, row_to as ended_on
        from chain_rows
        where (g, e, node_group, node_entity, row_to) not in (
            select g, e, node_group, node_entity, row_to from continued_ends
        )
{%- if include_retained_steps %}
           {# konsolidat#310 K2.4 review, finding 1: a node above e whose Ownership Period ended on the date of a Business
              Disposal of that node in its group that kept a stake at 'equity'. The stake's successor continues the
              link, but e steps to equity there (K2.4d), so that end cuts e's exit #}
           or (node_entity != e
               and (node_group, node_entity, row_to) in (
                   select consolidation_group, disposed_entity, disposal_date
                   from {{ source('epm_staging', 'business_disposals') }}
                   where retained_interest_method = 'equity' and toFloat64(retained_interest_pct) > 0.0
               )
               and (g, e, path_id, node_group, node_entity, row_to) not in (
                   select g, e, path_id, node_group, node_entity, on_date from retained_dead_paths
               ))
{%- endif %}
{%- if include_disposals %}
           {# konsol#660 B1, task T1: e's own node ended on the date of e's own Business Disposal in that group #}
           or (node_entity = e
               and (node_group, node_entity, row_to) in (
                   select consolidation_group, disposed_entity, disposal_date
                   from {{ source('epm_staging', 'business_disposals') }}
               ))
{%- endif %}
    )
{% endmacro %}


{# konsolidat#652 re-review, finding 1: the cut of each exit and the period it cuts, re-derived for the same tests. The
   tests used to take the exit period P from the model and look for the cut inside P's span, so a model that put P on
   the wrong period (on an end a successor continued in F, after the end that caused the exit) cut nothing there, and
   the tests agreed with it. Here the period is the Regular period that holds the cut, found from the calendar.

   exits names a relation with one row per exit event: consolidation_group, data_area_id, previous_fiscal_year,
   previous_fiscal_period, out_fiscal_year and out_fiscal_period (gold_ownership_exits, gold_budget_ownership_exits).
   The window of an exit holds the days after the last Regular period before the previous declared period, up to the
   day before F starts (F Regular) or the end of the last Regular period before F (F an Opening, Closing or Adjustment
   period). An end inside a Regular F never caused the exit at F: a link that ends inside a period keeps E for that
   period. cut_on (re-review, finding 2): the earliest causing end in the window on each path, since the first end
   on a path breaks it, then the latest of those across paths, since E leaves when its last path breaks. Ends in
   series on one path (the sub-group sold on 10 Mar, E's own link ended on 20 Mar) cut on 10 Mar; two parallel paths
   ending on 10 and 20 Mar cut on 20 Mar.

   One row per exit whose cut falls inside a declared Regular period, before its last day (an end on the last day
   removes no days): g, e, out_year, out_period (F, the exit's key), cut_year, cut_period, span_start, span_end (the
   period that holds the cut, epm_staging.fiscal_periods), cut_on, has_cut = 1.
   include_retained_steps and include_disposals are passed to exit_cause_ends_from_sources(): the budget's exits pass
   include_retained_steps=false and include_disposals=true.
   Used as `left join {{ exit_cuts_from_sources(ref('gold_ownership_exits')) }} as c`. #}
{% macro exit_cuts_from_sources(exits, include_retained_steps=true, include_disposals=false) %}
    (
        with ec_regular as (
            select toUInt16(fiscal_year) as ry, toUInt16(fiscal_period) as rp,
                min(start_date) as rs, max(end_date) as re
            from {{ source('epm_staging', 'fiscal_periods') }}
            where period_type = 'Regular'
            group by ry, rp
        ),

        ec_windows as (
            select x.consolidation_group as g, x.data_area_id as e,
                toUInt16(x.out_fiscal_year) as out_year, toUInt16(x.out_fiscal_period) as out_period,
                {# maxIf over no row reads 1970-01-01: no lower bound #}
                maxIf(r.re, (r.ry, r.rp) < (toUInt16(x.previous_fiscal_year), toUInt16(x.previous_fiscal_period)))
                    as opens_after,
                if(countIf((r.ry, r.rp) = (toUInt16(x.out_fiscal_year), toUInt16(x.out_fiscal_period))) > 0,
                   subtractDays(minIf(r.rs, (r.ry, r.rp) = (toUInt16(x.out_fiscal_year), toUInt16(x.out_fiscal_period))), 1),
                   maxIf(r.re, (r.ry, r.rp) < (toUInt16(x.out_fiscal_year), toUInt16(x.out_fiscal_period)))) as closes_on
            from {{ exits }} as x
            cross join ec_regular as r
            group by g, e, out_year, out_period
        ),

        ec_path_cuts as (
            select w.g as g, w.e as e, w.out_year as out_year, w.out_period as out_period, ce.path_id as path_id,
                min(ce.ended_on) as path_cut_on
            from ec_windows as w
            inner join {{ exit_cause_ends_from_sources(include_retained_steps, include_disposals) }} as ce
                on ce.g = w.g and ce.e = w.e
            where ce.ended_on > w.opens_after and ce.ended_on <= w.closes_on
            group by w.g, w.e, w.out_year, w.out_period, ce.path_id
        ),

        ec_cuts as (
            select g, e, out_year, out_period, max(path_cut_on) as cut_on
            from ec_path_cuts
            group by g, e, out_year, out_period
        )

        select c.g as g, c.e as e, c.out_year as out_year, c.out_period as out_period,
            r.ry as cut_year, r.rp as cut_period, r.rs as span_start, r.re as span_end,
            c.cut_on as cut_on, toUInt8(1) as has_cut
        from ec_cuts as c
        cross join ec_regular as r
        where r.rs <= c.cut_on and c.cut_on < r.re
    )
{% endmacro %}
