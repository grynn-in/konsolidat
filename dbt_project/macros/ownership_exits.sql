{# konsolidat#335, option A (decided 14 Nov 2026 by Deepak Pai): the exit events of the ownership graph.

   An exit event of an entity E from a group G: E was live in G in a declared period and is not live in the next
   one, F (the first period out), and no Business Disposal ended it. The event's period P is the period the
   derecognition journal for a bare link end (gold_ownership_exit_journal) posts in; it reverses everything the
   group carried for E through AND including P.

   P (#358 review F1, IFRS 10.25: derecognise when control is lost): the Regular period that HOLDS the end date
   that caused the exit (deal_period_holds(), lowest tuple, before F), the rule that puts a full disposal in the
   period holding its disposal_date. The ownership window (macros/ownership_resolution.sql) keeps a link that
   ended inside a period live for that period, so E is consolidated in P and the exit takes it out by P's end,
   as disposal line (0) does: an end on 15 March posts in March, not April. An end on the last day of a period
   is held through it: that period is P too (the window holds the link at the period end, and F is the next one).
   Where no end date caused the exit (a method change, a lapsed declaration), or no Regular period before F
   holds it, P = F: E is already not consolidated in F, so the journal reverses what was carried before it.
   Readers that need the first period E is no longer consolidated (the #257 stint boundary in
   gold_consolidated_trial_balance, the IC 'left' row) read F, out_fiscal_year / out_fiscal_period.

   Year end. An Opening, Closing or Adjustment period carries the state of the Regular period it follows
   (declared_periods()), so a link ended on the last day of a year's last Regular period is still live through
   Closing P13, Adjustment P14 and the next year's Opening P0, and F is the next Regular period, while P is the
   year's last Regular period. The window does not drop such a row in those boundary periods as it drops one
   ended by a disposal (ended_by_disposal): a successor or a transfer dated on the next day must still see
   the old row there. A layer-1 row of E in P14 or P0 after such an exit is therefore not reversed; the window
   rule for a bare end on a year's last day is a follow-up. A link ended inside the last Regular period, not on
   its last day, is not held in P14 or P0; P13 (judged as that Regular period) holds it.

   Live = the entity line-consolidates, or is equity-accounted, into G at the period: a complete ownership
   chain, consolidation_method full, proportional or equity (ownership_resolution_ctes: has_complete_chain
   and consolidation_method). Resolved exactly as gold_ic_reconciliation resolves its 'left' row, from the
   same CTEs on a period spine of declared_periods(), so an intercompany pair that leaves with E leaves in F
   (the first spine period at or after it). It does NOT read gold_entity_ownership: that model has rows only
   where a trial balance exists, so a missing row there is not an exit.

   Not an exit:
     - a successor Ownership Period, or an owner-to-owner transfer: E stays live, the chain is held at F
       (konsol#305-Q1-1, steps stay free);
     - a link ended by a Business Disposal of E (ended_by_disposal, ownership_resolution_ctes): the
       disposal journal derecognises E, line (0). A disposal that keeps a stake counts (konsolidat#310 K2.2):
       its successor, at method 'none' (out of the consolidation) or 'equity', is not a bare exit. Only E's own link counts; a sub-group's disposal ends E's
       window without a journal for E, so E exits, in the period holding the sub-group's disposal date.
   Out of scope here (a WARN names them, task X8): a step to equity, a share that drops through another path.

   One step to equity IS an exit (konsolidat#310 K2.4d; built under decision 1 of the K2.4 HMD, #310 comment
   7473565228): E steps from 'full' or 'proportional' to 'equity' because a Business Disposal of an entity ABOVE it on
   its chain kept a stake at 'equity'. From F on, the weakest-link method makes E an associate through the stake kept,
   so E stays live and no other rule raises an event, while the disposal journal reverses the disposed entity alone
   and its line 106 values the stake with E inside it. The exit takes E's line-consolidated balances out in P (the
   period holding the disposal date, as above), and the equity method carries E from F. Detected as: live in both
   periods, method_before 'full' or 'proportional', 'equity' at F, and a link on E's chain other than E's own ended in
   the window (ex_end_links) by a Business Disposal of that node in its group that kept a stake at 'equity'. A stake
   kept at 'none' needs no rule: E is then not live at F and exits above. E's own disposal is not this case (its
   journal derecognises E). Actuals only (include_retained_steps): the budget (gold_budget_ownership_exits) takes no
   such row before konsol#660 B1; its exit layer would post it as a bare end. exit_kind is 'bare'.
   The budget's own disposal (konsol#660 B1, task T1; include_disposals, so the actuals are unchanged). The budget has no
   disposal journal, so with include_disposals=true a link of E ended by E's own Business Disposal is an exit of E,
   exit_kind 'disposal', and that end is a causing end although a successor continues it: the stake kept, at 'none'
   or 'equity', does not keep E consolidated. The disposal date is the cut. A stake kept at 'none' already made an
   event (E is not live at F) but with no cut, so a mid-period sale under 'Pro-rate by days' kept the whole period's
   P&L; one kept at 'equity' made none (E is live at F), so it is taken as a step to equity of E itself: method_before
   'full' or 'proportional', 'equity' at F, E's own link ended by its own disposal that kept a stake at 'equity'.
   Known limits after K2.4d (konsolidat#310, to be filed): an intercompany balance between the disposed entity and E is
   no longer eliminated once both are equity-accounted, and a dividend from E to the disposed entity is counted twice
   (in the disposed entity's profit and in E's, each picked up by the equity method).

   One row per event: consolidation_group, data_area_id, fiscal_year, fiscal_period (P, the exit period),
   out_fiscal_year, out_fiscal_period (F), previous_fiscal_year, previous_fiscal_period (the declared period
   before F), method_before, share_before (effective_ownership_pct, 0..1 as ownership_resolution_ctes carries
   it), end_date (the latest end date of a link on E's chain that falls from the previous period's start up to the
   day before F starts, for a Regular F, or before F's window end otherwise; NULL when none does, e.g. a method
   change), cut_date (below), exit_kind (below), own_link_ended (1 when E's own link is among the ends end_date reads,
   over the same window; PR #424 re-review round 3, finding 1: end_date is the latest end on the whole chain, so it
   cannot tell an exit caused by an ancestor's sale from one where E's own link ended first). own_link_ended counts
   E's own link whether or not its end caused the exit (an end a successor continues counts too): it only stops
   assert_exit_accounts_declared clearing a held-through ancestor, so it errs toward refusing, never toward a silent
   pass. konsolidat#652 re-review, finding 1: the window used to run to F's end, so an end inside
   F that a successor continued (the exit caused in P by an earlier end) put end_date, and P, on F.

   cut_date (konsolidat#652 review, finding 1): the date that drives an amount, the end of the link whose ending
   caused the exit. A causing end is one in the same window that no other Ownership Period on the same node of E's
   chain picks up the next day: an end that a successor or an owner-to-owner transfer continues did not take E out.
   cut_date is the earliest causing end on each path (consolidation_ancestry.path_id; the first end breaks a path),
   then the latest of those across paths (E leaves when its last path breaks; re-review, finding 2).
   An ancestor's end by its Business Disposal that kept a stake at 'equity' is a causing end although the stake's
   successor picks it up (konsolidat#310 K2.4 review, finding 1): the step to equity it causes is the exit, so its
   disposal date is the cut, and a mid-period sale under 'Pro-rate by days' posts line 106 for the descendant. Only on a
   path E still holds on the disposal date (K2.4 re-review, finding 2: every link below the sold node held then); an end
   on a path E has left neither cuts E's exit nor makes E's step to equity an exit. Actuals only (re-review, finding 1).
   NULL where no link end caused the exit (a method change, a lapsed declaration): the exit is then at a period end,
   so there is no mid-period cut, no line 106 (gold_ownership_exit_journal) or 105 (gold_fully_consolidated_budget)
   and no ERROR (assert_partial_period_treatment_declared, assert_budget_exit_treatment_declared rule 3). end_date
   keeps its meaning for the readers that place the exit on the calendar (P above, the goodwill amortisation stop,
   assert_exit_accounts_declared, the derecognition tests' anchor). Example: E's link moves owner to owner on 10 Mar
   (the successor starts 11 Mar) and its method declaration lapses from April: end_date is 10 Mar and P is March,
   but cut_date is NULL, so March's P&L, all of which the group held, stays whole. The journals and both ERRORs
   read cut_date only inside P's span. With the window stopped at a Regular F's start, every end in it falls in the
   period before F, so a causing end and a later continued end share P: E's link ends 10 Mar (sold), and the
   sub-group above it moves to a successor on 15 Apr: P is March and the cut 10 Mar, where it used to be P = F = April
   with nothing cut.

   A macro returning a subquery, not a model, for the reason declared_periods() is: no node to build or
   order. Used as `from {{ ownership_exits() }} as x`. #}
{# konsol#552 D2 (Q2 b): include_disposals=false (the default, the actuals) leaves out an exit whose link a
   Business Disposal of E ended (a stake kept or not, konsolidat#310 K2.2). include_disposals=true keeps those rows, for the budget, which has no disposal
   journal (gold_budget_ownership_exits). The result then carries exit_kind: 'disposal' for such a row, 'bare'
   for every other. Both variants return the column, so a reader selects columns by name. konsol#660 B1 (T1): with
   include_disposals=true, E's own disposal also cuts its exit, and one that kept a stake at 'equity' is an event
   (header, "The budget's own disposal").
   konsolidat#310 K2.4d: include_retained_steps=true (the default, the actuals) adds the step to equity under an
   ancestor's retained 'equity' stake (header). The budget passes false until konsol#660 B1. #}
{% macro ownership_exits(include_disposals=false, include_retained_steps=true) %}
    (
        with ex_entities as (
            select distinct data_area_id
            from {{ source('epm_staging', 'consolidation_ancestry') }}
            where consolidation_group != '' and data_area_id != ''
        ),

        ex_entity_periods as (
            select
                e.data_area_id as data_area_id,
                dp.fiscal_year as fiscal_year,
                dp.fiscal_period as fiscal_period,
                dp.window_start_date as period_start_date,
                dp.window_end_date as period_date
            from ex_entities as e
            cross join {{ declared_periods() }} as dp
        ),

        {{ ownership_resolution_ctes('ex_entity_periods', 'ex_') }},

        ex_state as (
            select
                consolidation_group, data_area_id, fiscal_year, fiscal_period, period_start_date, period_date,
                toUInt8(has_complete_chain = 1 and consolidation_method in ('full', 'proportional', 'equity')) as is_live,
                consolidation_method,
                effective_ownership_pct
            from ex_resolution
        ),

        ex_marked as (
            select
                *,
                lagInFrame(is_live, 1, toUInt8(0)) over w as prev_live,
                lagInFrame(fiscal_year, 1, toUInt16(0)) over w as prev_fiscal_year,
                lagInFrame(fiscal_period, 1, toUInt16(0)) over w as prev_fiscal_period,
                lagInFrame(period_start_date, 1, toDate('1970-01-01')) over w as prev_start_date,
                lagInFrame(period_date, 1, toDate('1970-01-01')) over w as prev_date,
                lagInFrame(consolidation_method, 1, '') over w as prev_method,
                lagInFrame(effective_ownership_pct, 1, toFloat64(0)) over w as prev_share
            from ex_state
            window w as (
                partition by consolidation_group, data_area_id
                order by fiscal_year, fiscal_period
                rows between unbounded preceding and current row
            )
        ),

        ex_candidates as (
            select
                *,
                toUInt8((fiscal_year, fiscal_period) in (
                    select fiscal_year, fiscal_period from {{ declared_periods() }} where period_type = 'Regular'
                )) as out_is_regular
            from ex_marked
            where prev_live = 1
              and (is_live = 0
{%- if include_retained_steps or include_disposals %}
                   {# K2.4d: a step to equity; kept below only when an ancestor's retained 'equity' disposal caused it,
                      or (konsol#660 B1, include_disposals) E's own disposal that kept a stake at 'equity' #}
                   or (is_live = 1 and prev_method in ('full', 'proportional') and consolidation_method = 'equity')
{%- endif %}
              )
        ),

{%- if include_retained_steps %}
        {# konsolidat#310 K2.4 re-review, finding 2: (G, E, path, node, disposal date) where a node above E on that path
           was sold keeping a stake at 'equity', but a link below the node on the path is not held on the disposal date:
           E had already left that path (moved to another owner, or ended), so the disposal neither steps E to equity
           nor cuts its exit. Held is the rule assert_disposal_accounts_declared applies (retained_equity_link_held): an
           Ownership Period of the link covering the date at a method other than 'none', or no Ownership Period of the
           link at all (assert_ownership_chain_complete reports that). join_use_nulls=0: a miss reads data_area_id ''. #}
        ex_retained_dead_paths as (
            select g, e, path_id, node_group, node_entity, on_date
            from (
                select
                    u.consolidation_group as g,
                    u.data_area_id as e,
                    u.path_id as path_id,
                    u.link_group as node_group,
                    u.link_data_area_id as node_entity,
                    bd.disposal_date as on_date,
                    b.link_group as below_group,
                    b.link_data_area_id as below_entity,
                    b.link_owner_group as below_owner_group,
                    b.link_owner_data_area_id as below_owner_entity,
                    countIf(op.data_area_id != '') as n_rows,
                    countIf(op.data_area_id != '' and op.effective_date <= bd.disposal_date
                            and op.end_date >= bd.disposal_date and op.consolidation_method != 'none') as n_held
                from ex_ancestry as u
                inner join {{ source('epm_staging', 'business_disposals') }} as bd
                    on bd.consolidation_group = u.link_group and bd.disposed_entity = u.link_data_area_id
                inner join ex_ancestry as b
                    on b.consolidation_group = u.consolidation_group and b.data_area_id = u.data_area_id
                    and b.path_id = u.path_id
                left join {{ source('epm_staging', 'ownership_periods') }} as op
                    on op.consolidation_group = b.link_group
                    and op.data_area_id = b.link_data_area_id
                    and op.owner_group = b.link_owner_group
                    and op.owner_data_area_id = b.link_owner_data_area_id
                where u.link_data_area_id != u.data_area_id
                  and b.link_depth > u.link_depth
                  and bd.retained_interest_method = 'equity' and toFloat64(bd.retained_interest_pct) > 0.0
                group by g, e, path_id, node_group, node_entity, on_date,
                         below_group, below_entity, below_owner_group, below_owner_entity
            )
            where n_rows > 0 and n_held = 0
        ),
{%- endif %}

        {# the links of E's chain that ended since the previous period began and before F, one row per (exit, ended row).
           konsolidat#652 re-review, finding 1: for a Regular F the window stops at F's start. A link that ends inside a
           Regular period keeps E live for that period (macros/ownership_resolution.sql), so an end inside F never caused
           the exit at F; read up to F's end, a later end that a successor continues in F placed P on F. An Opening,
           Closing or Adjustment F keeps the bound at its window end (window_end_date), which is already before it. #}
        ex_end_links as (
            select
                c.consolidation_group as consolidation_group,
                c.data_area_id as data_area_id,
                c.fiscal_year as fiscal_year,
                c.fiscal_period as fiscal_period,
                a.link_group as node_group,
                a.link_data_area_id as node_entity,
                a.path_id as path_id,
                assumeNotNull(o.end_date) as link_end,
                {# only E's own link is derecognised by E's disposal journal #}
                toUInt8(a.link_data_area_id = c.data_area_id and coalesce(o.ended_by_disposal, 0) = 1) as own_disposal,
                {# PR #424 re-review round 3, finding 1: this row is E's own link (the node of E itself) #}
                toUInt8(a.link_data_area_id = c.data_area_id) as own_link,
                {# K2.4d: a node above E ended by a Business Disposal of it in its group that kept a stake at 'equity'.
                   konsolidat#310 K2.4 re-review, finding 1: actuals only (include_retained_steps). The budget takes no
                   step to equity before konsol#660 B1, so such an end must not cut its exit either. Re-review,
                   finding 2: only on a path E still holds on the disposal date (ex_retained_dead_paths). #}
{%- if include_retained_steps %}
                toUInt8(a.link_data_area_id != c.data_area_id and o.ended_by_retained = 1
                    and (o.consolidation_group, o.data_area_id, assumeNotNull(o.end_date)) in (
                        select consolidation_group, disposed_entity, disposal_date
                        from {{ source('epm_staging', 'business_disposals') }}
                        where retained_interest_method = 'equity' and toFloat64(retained_interest_pct) > 0.0
                    )
                    and (c.consolidation_group, c.data_area_id, a.path_id, a.link_group, a.link_data_area_id,
                         assumeNotNull(o.end_date)) not in (
                        select g, e, path_id, node_group, node_entity, on_date from ex_retained_dead_paths
                    )) as ancestor_retained_equity
{%- else %}
                toUInt8(0) as ancestor_retained_equity
{%- endif %},
                {# konsol#660 B1, task T1 (include_disposals, the budget only): E's own link ended by E's own Business
                   Disposal that kept a stake at 'equity'. E steps to equity there and the budget, which has no disposal
                   journal, exits it (header, "The budget's own disposal"). #}
{%- if include_disposals %}
                toUInt8(a.link_data_area_id = c.data_area_id and o.ended_by_retained = 1
                    and (o.consolidation_group, o.data_area_id, assumeNotNull(o.end_date)) in (
                        select consolidation_group, disposed_entity, disposal_date
                        from {{ source('epm_staging', 'business_disposals') }}
                        where retained_interest_method = 'equity' and toFloat64(retained_interest_pct) > 0.0
                    )) as own_retained_equity
{%- else %}
                toUInt8(0) as own_retained_equity
{%- endif %}
            from ex_candidates as c
            inner join ex_ancestry as a
                on a.consolidation_group = c.consolidation_group and a.data_area_id = c.data_area_id
            inner join ex_ownership as o
                on o.consolidation_group = a.link_group
                and o.data_area_id = a.link_data_area_id
                and o.owner_group = a.link_owner_group
                and o.owner_data_area_id = a.link_owner_data_area_id
            where o.end_date >= least(c.prev_start_date, c.prev_date)
              and o.end_date < if(c.out_is_regular = 1, c.period_start_date, c.period_date)
        ),

        {# konsolidat#652 review, finding 1: an end that another Ownership Period on the same node of E's chain picks up
           the next day (a successor, or an owner-to-owner transfer) did not break the chain, so it did not cause the
           exit. The other row must be on E's chain in G (ex_ancestry), so a transfer to an owner outside the group
           still causes it. #}
        ex_continued as (
            select
                e.consolidation_group as consolidation_group,
                e.data_area_id as data_area_id,
                e.fiscal_year as fiscal_year,
                e.fiscal_period as fiscal_period,
                e.node_group as node_group,
                e.node_entity as node_entity,
                e.link_end as link_end
            from ex_end_links as e
            inner join ex_ancestry as a2
                on a2.consolidation_group = e.consolidation_group and a2.data_area_id = e.data_area_id
                and a2.link_group = e.node_group and a2.link_data_area_id = e.node_entity
            inner join ex_ownership as o2
                on o2.consolidation_group = a2.link_group
                and o2.data_area_id = a2.link_data_area_id
                and o2.owner_group = a2.link_owner_group
                and o2.owner_data_area_id = a2.link_owner_data_area_id
            where o2.effective_date <= addDays(e.link_end, 1)
              and coalesce(o2.end_date, toDate('2149-06-06')) > e.link_end
        ),

        {# each ended row, marked whether its end caused the exit (no other row on the node continues it).
           konsolidat#310 K2.4 review, finding 1: an ancestor's end by a Business Disposal that kept a stake at 'equity'
           (ancestor_retained_equity) causes it although the stake's successor continues the link: E steps to equity
           there (K2.4d), so the disposal date is the cut and a 'Pro-rate by days' root gets its line 106. #}
        ex_end_marks as (
            select
                el.*,
                toUInt8(el.ancestor_retained_equity = 1
{%- if include_disposals %}
                    {# konsol#660 B1, task T1: E's own disposal is the cause of its budget exit, a stake kept or not:
                       the stake's successor ('equity' or 'none') continues the link but does not keep E consolidated #}
                    or el.own_disposal = 1
{%- endif %}
                    or (el.consolidation_group, el.data_area_id, el.fiscal_year, el.fiscal_period,
                         el.node_group, el.node_entity, el.link_end) not in (
                    select consolidation_group, data_area_id, fiscal_year, fiscal_period,
                           node_group, node_entity, link_end
                    from ex_continued
                )) as is_cause
            from ex_end_links as el
        ),

        {# per exit: every end (end_date, as before) and whether E's own disposal ended it #}
        ex_ends as (
            select
                consolidation_group,
                data_area_id,
                fiscal_year,
                fiscal_period,
                count() as n_ends,
                max(link_end) as last_end,
                max(own_disposal) as ended_by_own_disposal,
                {# PR #424 re-review round 3, finding 1, over #652's narrowed window: plain max, not only causing ends,
                   so a doubt refuses (assert_exit_accounts_declared) rather than passes #}
                max(own_link) as own_link_ended,
                max(ancestor_retained_equity) as stepped_by_retained_equity,
                max(own_retained_equity) as own_retained_equity
            from ex_end_marks
            group by consolidation_group, data_area_id, fiscal_year, fiscal_period
        ),

        {# konsolidat#652 re-review, finding 2: the cut. The first causing end on a path breaks it, so each path counts
           its earliest; E leaves when its last path breaks, so the cut is the latest of those across paths. Ends in
           series on one path (the sub-group sold on 10 Mar, E's own link ended on 20 Mar) cut on 10 Mar, where the
           latest causing end took 20 Mar. #}
        ex_path_cuts as (
            select consolidation_group, data_area_id, fiscal_year, fiscal_period, path_id,
                min(link_end) as path_cut_end
            from ex_end_marks
            where is_cause = 1
            group by consolidation_group, data_area_id, fiscal_year, fiscal_period, path_id
        ),

        ex_cuts as (
            select consolidation_group, data_area_id, fiscal_year, fiscal_period,
                max(path_cut_end) as cut_end,
                toUInt8(1) as has_cut
            from ex_path_cuts
            group by consolidation_group, data_area_id, fiscal_year, fiscal_period
        ),

        {# P: the Regular period holding the end (deal_period_holds()), lowest tuple, before F #}
        ex_holding as (
            select
                en.consolidation_group as consolidation_group,
                en.data_area_id as data_area_id,
                en.fiscal_year as fiscal_year,
                en.fiscal_period as fiscal_period,
                min((dp.fiscal_year, dp.fiscal_period)) as holding_period,
                toUInt8(1) as has_holding
            from ex_ends as en
            cross join {{ declared_periods() }} as dp
            where {{ deal_period_holds('dp', 'en.last_end') }}
              and (dp.fiscal_year, dp.fiscal_period) < (en.fiscal_year, en.fiscal_period)
            group by en.consolidation_group, en.data_area_id, en.fiscal_year, en.fiscal_period
        )

        select
            c.consolidation_group as consolidation_group,
            c.data_area_id as data_area_id,
            {# join_use_nulls=0: no holding period reads has_holding = 0, and P = F #}
            if(h.has_holding = 1, tupleElement(h.holding_period, 1), c.fiscal_year) as fiscal_year,
            if(h.has_holding = 1, tupleElement(h.holding_period, 2), c.fiscal_period) as fiscal_period,
            c.fiscal_year as out_fiscal_year,
            c.fiscal_period as out_fiscal_period,
            c.prev_fiscal_year as previous_fiscal_year,
            c.prev_fiscal_period as previous_fiscal_period,
            c.prev_method as method_before,
            c.prev_share as share_before,
            {# join_use_nulls=0: a miss reads n_ends = 0 #}
            if(en.n_ends = 0, cast(null as Nullable(Date)), cast(en.last_end as Nullable(Date))) as end_date,
            {# join_use_nulls=0: a miss reads has_cut = 0, so no cut #}
            if(cu.has_cut = 1, cast(cu.cut_end as Nullable(Date)), cast(null as Nullable(Date))) as cut_date,
            {# join_use_nulls=0: a miss reads ended_by_own_disposal = 0, so 'bare' #}
            if(en.ended_by_own_disposal = 1, 'disposal', 'bare') as exit_kind,
            {# join_use_nulls=0: a miss reads 0 #}
            toUInt8(coalesce(en.own_link_ended, 0)) as own_link_ended
        from ex_candidates as c
        left join ex_ends as en
            on en.consolidation_group = c.consolidation_group and en.data_area_id = c.data_area_id
            and en.fiscal_year = c.fiscal_year and en.fiscal_period = c.fiscal_period
        left join ex_holding as h
            on h.consolidation_group = c.consolidation_group and h.data_area_id = c.data_area_id
            and h.fiscal_year = c.fiscal_year and h.fiscal_period = c.fiscal_period
        left join ex_cuts as cu
            on cu.consolidation_group = c.consolidation_group and cu.data_area_id = c.data_area_id
            and cu.fiscal_year = c.fiscal_year and cu.fiscal_period = c.fiscal_period
        where 1 = 1
{%- if not include_disposals %}
          and coalesce(en.ended_by_own_disposal, 0) = 0
{%- endif %}
{%- if include_retained_steps or include_disposals %}
          {# K2.4d: a candidate still live at F is a step to equity, an exit only when an ancestor's retained 'equity'
             disposal caused it, or (konsol#660 B1, include_disposals) E's own disposal that kept a stake at 'equity'.
             join_use_nulls=0: a miss reads 0 #}
          and (c.is_live = 0 or en.stepped_by_retained_equity = 1 or en.own_retained_equity = 1)
{%- endif %}
    )
{% endmacro %}
