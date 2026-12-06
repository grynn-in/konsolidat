-- konsolidat#335, option A (decided 14 Nov 2026 by Deepak Pai), task X2: an ownership exit whose group root has
-- not declared the accounts the exit journal (gold_ownership_exit_journal, tasks X3-X5) will post to. dbt never
-- assumes an account code (design §1), so an undeclared account would post to main_account '' or be dropped;
-- this test stops the build and names it. One row per exit event and field: group, entity, exit period, field,
-- the value found, and why it is not acceptable. It mirrors assert_disposal_accounts_declared, whose rule it reuses.
-- Fixtures: test_fixtures/assert_exit_accounts_declared.must_flag.sql (4 rows), .declared.sql (passes), .legacy_partly_owned.must_flag.sql (1 row), .zero_balance.sql
-- (passes), .flagged_without_disposal.must_flag.sql (1 row), .held_through_own_link_end.must_flag.sql (1 row),
-- .own_link_end_then_ancestor_sold.must_flag.sql (1 row), .ancestor_sold.sql (passes).
--
-- Exit events come from macros/ownership_exits() (X1): E live in G the previous declared period, not live in P,
-- not ended by its own full Business Disposal. Read from gold_ownership_exits, the macro materialised once (task
-- X22): this test referenced the macro four times, each a copy of the ownership graph. The accounts are required only for an exit whose journal posts
-- something (konsolidat#335 review F3): an exit with carried lines in gold_ownership_exit_journal (joined on
-- group, entity, exit period; ref()d so dbt orders it). An exit with no carried balances (e.g. a legacy link
-- ended years ago with no trial balance rows) posts nothing and needs no account.
-- The journal posts NOTHING while the root's exit_gain_loss_account is undeclared (its `!= ''` filter), so its
-- lines cannot be the only evidence: an undeclared account would hide the very exit that needs it. The second
-- evidence is the carried balance itself, read where the journal reads it: gold_consolidated_trial_balance,
-- non-equity balance sheet accounts of (group, entity) summed over the periods before the exit period, any
-- account above the materiality floor, from the period after the previous exit (or full Business Disposal) of the
-- entity in the group up to AND INCLUDING the exit period P: the span the journal reverses (its from_ord bound,
-- #358 re-review F2). Balances that first appear in P count; the evidence read strictly before P let an entity
-- bought and lost with its first balances in P pass with no account declared. (Goodwill, FVA and NCI come from
-- other layers; they exist only with an acquisition, whose balance sheet accounts show here too.)
--
-- What is required:
--   root_row                  the group's root row in epm_gold.consolidation_groups (data_area_id = ''), read with
--                             any() per column as gold_business_disposal_journal reads it; every exit
--   exit_gain_loss_account    when the exit carries balances (journal lines, or CTB balances): the balancing line. May equal the disposal
--                             account; never falls back to it
--   nci_account               when the exit journal carries an NCI line (account_role 'nci')
--   is_disposal               always: a link ending on this exit's end date with is_disposal = 1 but no submitted
--                             Business Disposal (a stake kept or not, konsolidat#310 K2.2) is not a Business
--                             Disposal in the warehouse (ownership_resolution ended_by_disposal needs both), so its end posts as
--                             an exit. Reason 'is_disposal_without_business_disposal': fix the data (submit the
--                             disposal, or clear is_disposal)
--   business_combination      refused (PR #424 re-review finding 4; standing rule, NOT Deepak Pai's own pick): a bare
--                             exit that carries something, of a partly owned subsidiary (method_before 'full',
--                             share_before below 1) with no Business Combination of (G, E) in its stint. Its opening
--                             NCI is a topside line the exit journal cannot derecognise. Fixtures
--                             .legacy_partly_owned.must_flag (1 row) and .declared (with its Business Combination,
--                             passes)
--   held_through              refused: as business_combination, but an ancestor of E has a Business Combination in G
--                             (the group bought the sub-group that holds E); named with its own message. Not refused
--                             (PR #424 re-review rounds 2 and 3, finding 1) when E's own link did not end and a full
--                             Business Disposal of that ancestor in G, in E's stint and on or before the exit's date,
--                             took E out: the group sold the sub-group and E left with it. Fixtures
--                             .held_through_own_link_end.must_flag (E's own link ends, S keeps E: 1 row),
--                             .own_link_end_then_ancestor_sold.must_flag (E's own link ends, S sold later in the period:
--                             1 row) and .ancestor_sold (S sold: passes)
-- A declared account must be a Published posting leaf of the chart: the same rule as
-- assert_disposal_accounts_declared, membership in silver_main_accounts (status 'Published', is_group = 0,
-- main_account_id != '').
with root as (
    select
        consolidation_group,
        count() as n_root,
        any(exit_gain_loss_account) as exit_gain_loss_account,
        any(nci_account) as nci_account
    from {{ source('epm_gold', 'consolidation_groups') }}
    where data_area_id = ''
    group by consolidation_group
),

chart as (
    select main_account_id
    from {{ ref('silver_main_accounts') }}
    where main_account_id != ''
    group by main_account_id
),

{# the lower bound of what each exit reverses, as gold_ownership_exit_journal computes from_ord: the period after the
   entity's previous exit, and after its latest full Business Disposal before P (ord = FY x 1000 + period; 0 = all
   history, join_use_nulls = 0 reads an absent earlier event as 0) #}
exit_prev as (
    select
        consolidation_group, data_area_id, fiscal_year, fiscal_period,
        lagInFrame(toUInt32(fiscal_year) * 1000 + fiscal_period, 1, toUInt32(0)) over (
            partition by consolidation_group, data_area_id
            order by fiscal_year, fiscal_period
            rows between unbounded preceding and current row
        ) as previous_exit_ord
    from {{ ref('gold_ownership_exits') }}
),

exit_prev_disposal as (
    select
        x.consolidation_group as consolidation_group,
        x.data_area_id as data_area_id,
        x.fiscal_year as fiscal_year,
        x.fiscal_period as fiscal_period,
        max(toUInt32(d.fiscal_year) * 1000 + d.fiscal_period) as disposal_ord
    from {{ ref('gold_ownership_exits') }} as x
    inner join (
        select distinct consolidation_group, data_area_id, fiscal_year, fiscal_period
        from {{ ref('gold_business_disposal_journal') }}
    ) as d
        on d.consolidation_group = x.consolidation_group
        and d.data_area_id = x.data_area_id
    where (toUInt16(d.fiscal_year), toUInt16(d.fiscal_period)) < (x.fiscal_year, x.fiscal_period)
    group by x.consolidation_group, x.data_area_id, x.fiscal_year, x.fiscal_period
),

exit_span as (
    select
        x.consolidation_group as consolidation_group,
        x.data_area_id as data_area_id,
        x.fiscal_year as fiscal_year,
        x.fiscal_period as fiscal_period,
        greatest(if(pe.previous_exit_ord = 0, toUInt32(0), pe.previous_exit_ord + 1),
                 if(pd.disposal_ord = 0, toUInt32(0), pd.disposal_ord + 1)) as from_ord
    from {{ ref('gold_ownership_exits') }} as x
    left join exit_prev as pe
        on pe.consolidation_group = x.consolidation_group and pe.data_area_id = x.data_area_id
        and pe.fiscal_year = x.fiscal_year and pe.fiscal_period = x.fiscal_period
    left join exit_prev_disposal as pd
        on pd.consolidation_group = x.consolidation_group and pd.data_area_id = x.data_area_id
        and pd.fiscal_year = x.fiscal_year and pd.fiscal_period = x.fiscal_period
),

ctb_carried as (
    select
        x.consolidation_group as consolidation_group,
        x.data_area_id as data_area_id,
        toUInt16(x.fiscal_year) as fiscal_year,
        toUInt16(x.fiscal_period) as fiscal_period,
        c.main_account as main_account,
        sum(toFloat64(coalesce(c.group_amount, 0.0))) as amount
    from exit_span as x
    inner join {{ ref('gold_consolidated_trial_balance') }} as c
        on c.consolidation_group = x.consolidation_group and c.data_area_id = x.data_area_id
    inner join (
        select main_account_id
        from {{ ref('silver_main_accounts') }}
        where is_balance_sheet = 1 and is_equity = 0
        group by main_account_id
    ) as a
        on a.main_account_id = c.main_account
    where toUInt32(c.fiscal_year) * 1000 + toUInt32(c.fiscal_period) >= x.from_ord
        and toUInt32(c.fiscal_year) * 1000 + toUInt32(c.fiscal_period)
        <= toUInt32(x.fiscal_year) * 1000 + toUInt32(x.fiscal_period)
    group by x.consolidation_group, x.data_area_id, x.fiscal_year, x.fiscal_period, c.main_account
    having abs(amount) > {{ materiality_floor() }}
),

ctb_flag as (
    select consolidation_group, data_area_id, fiscal_year, fiscal_period, count() as n_accounts
    from ctb_carried
    group by consolidation_group, data_area_id, fiscal_year, fiscal_period
),

carried as (
    select
        consolidation_group,
        data_area_id,
        toUInt16(fiscal_year) as fiscal_year,
        toUInt16(fiscal_period) as fiscal_period,
        count() as n_lines,
        max(account_role = 'nci') as has_nci_line
    from {{ ref('gold_ownership_exit_journal') }}
    where account_role != 'gain_loss'
    group by consolidation_group, data_area_id, fiscal_year, fiscal_period
),

disposal_flagged as (
    select distinct consolidation_group, data_area_id, end_date
    from {{ source('epm_staging', 'ownership_periods') }}
    where is_disposal = 1
),

{# PR #424 re-review finding 4 (chosen under the 5 Nov 2026 standing rule, no silent fallback; NOT Deepak Pai's own
   pick): a bare exit of a PARTLY OWNED subsidiary (method_before 'full', share_before below 1) with no Business
   Combination of (G, E) in its stint. Such a subsidiary was owned before the first trial balance: its opening NCI is a
   topside line, which the exit journal's line 104 does not read, so the NCI would stay on nci_account (and
   assert_nci_derecognised_on_disposal would later blame a correct disposal for it). The stint starts after the latest
   earlier derecognition of (G, E): a Business Disposal dated before this exit's date, or an earlier exit's date. The
   exit's date is its end_date, or the end of P when no end date caused it (a method change). As in
   assert_disposal_accounts_declared, an entity held through an ANCESTOR's Business Combination gets its own row
   (field held_through). Only an exit that carries something is refused (has_carried). #}
exit_dates as (
    select
        x.consolidation_group as consolidation_group,
        x.data_area_id as data_area_id,
        x.fiscal_year as fiscal_year,
        x.fiscal_period as fiscal_period,
        x.method_before as method_before,
        x.share_before as share_before,
        ifNull(x.end_date, pe.period_end) as exit_date,
        x.own_link_ended as own_link_ended
    from {{ ref('gold_ownership_exits') }} as x
    inner join (
        select toUInt16(fiscal_year) as fiscal_year, toUInt16(fiscal_period) as fiscal_period, max(end_date) as period_end
        from {{ source('epm_staging', 'fiscal_periods') }}
        group by fiscal_year, fiscal_period
    ) as pe
        on pe.fiscal_year = toUInt16(x.fiscal_year) and pe.fiscal_period = toUInt16(x.fiscal_period)
),

-- the latest earlier derecognition of (G, E) before each exit: 1970-01-01 when none (UNION ALL + GROUP BY, so no
-- join miss is read under join_use_nulls = 0)
exit_stint_start as (
    select consolidation_group, data_area_id, fiscal_year, fiscal_period, max(previous_date) as stint_start
    from (
        select consolidation_group, data_area_id, fiscal_year, fiscal_period, toDate('1970-01-01') as previous_date
        from exit_dates

        union all

        select x.consolidation_group, x.data_area_id, x.fiscal_year, x.fiscal_period, o.exit_date
        from exit_dates as x
        inner join exit_dates as o
            on o.consolidation_group = x.consolidation_group and o.data_area_id = x.data_area_id
        where (o.fiscal_year, o.fiscal_period) < (x.fiscal_year, x.fiscal_period)

        union all

        select x.consolidation_group, x.data_area_id, x.fiscal_year, x.fiscal_period, bd.disposal_date
        from exit_dates as x
        inner join {{ source('epm_staging', 'business_disposals') }} as bd
            on bd.consolidation_group = x.consolidation_group and bd.disposed_entity = x.data_area_id
        where bd.disposal_date < x.exit_date
    )
    group by consolidation_group, data_area_id, fiscal_year, fiscal_period
),

exit_combination as (
    select
        x.consolidation_group as consolidation_group,
        x.data_area_id as data_area_id,
        x.fiscal_year as fiscal_year,
        x.fiscal_period as fiscal_period,
        count() as n_combinations
    from exit_dates as x
    inner join exit_stint_start as st
        on st.consolidation_group = x.consolidation_group and st.data_area_id = x.data_area_id
        and st.fiscal_year = x.fiscal_year and st.fiscal_period = x.fiscal_period
    inner join {{ source('epm_staging', 'business_combinations') }} as bc
        on bc.consolidation_group = x.consolidation_group and bc.acquired_entity = x.data_area_id
    where bc.acquisition_date <= x.exit_date
      and bc.acquisition_date > st.stint_start
    group by x.consolidation_group, x.data_area_id, x.fiscal_year, x.fiscal_period
),

{# PR #424 re-review round 2, finding 1, narrowed in round 3, finding 1 (standing rule, NOT Deepak Pai's own pick): an
   ancestor whose Business Disposal in this group took E out is not a holding-through cause, a stake kept or not
   (konsolidat#310 K2.3: a disposal that keeps a stake posts the same lines 0-104 as a full one; before K2.3,
   retained interest 0 only).
   The group sold the sub-group S and E left with it: S's disposal reverses the NCI at acquisition (line 104) and E's
   exit journal reverses E's NCI attribution. Only when E's OWN link did not end (own_link_ended = 0, ownership_exits):
   end_date is the latest end on E's whole chain, so a date or period match also cleared S when E's own link ended
   first and S was sold later in the period. The disposal is in E's stint (after its latest earlier derecognition,
   exit_stint_start) and on or before the exit's date. The refusal stays when E's own link ends, S sold or not. #}
exit_ancestor_disposed as (
    select
        x.consolidation_group as consolidation_group,
        x.data_area_id as data_area_id,
        x.fiscal_year as fiscal_year,
        x.fiscal_period as fiscal_period,
        bd.disposed_entity as ancestor
    from exit_dates as x
    inner join exit_stint_start as st
        on st.consolidation_group = x.consolidation_group and st.data_area_id = x.data_area_id
        and st.fiscal_year = x.fiscal_year and st.fiscal_period = x.fiscal_period
    inner join {{ source('epm_staging', 'business_disposals') }} as bd
        on bd.consolidation_group = x.consolidation_group
    where x.own_link_ended = 0
      and bd.disposed_entity != x.data_area_id
      and bd.disposal_date <= x.exit_date
      and bd.disposal_date > st.stint_start
),

exit_ancestor_combination as (
    select
        x.consolidation_group as consolidation_group,
        x.data_area_id as data_area_id,
        x.fiscal_year as fiscal_year,
        x.fiscal_period as fiscal_period,
        arrayStringConcat(arraySort(groupUniqArray(bc.acquired_entity)), ', ') as all_ancestors,
        arrayStringConcat(arraySort(groupUniqArrayIf(bc.acquired_entity,
            (x.consolidation_group, x.data_area_id, x.fiscal_year, x.fiscal_period, bc.acquired_entity) not in (
                select consolidation_group, data_area_id, fiscal_year, fiscal_period, ancestor from exit_ancestor_disposed))), ', ') as ancestors
    from exit_dates as x
    inner join {{ source('epm_staging', 'consolidation_ancestry') }} as a
        on a.consolidation_group = x.consolidation_group and a.data_area_id = x.data_area_id
    inner join {{ source('epm_staging', 'business_combinations') }} as bc
        on bc.consolidation_group = x.consolidation_group and bc.acquired_entity = a.link_data_area_id
    where a.link_data_area_id != x.data_area_id
      and a.link_data_area_id != ''
      and bc.acquisition_date <= x.exit_date
    group by x.consolidation_group, x.data_area_id, x.fiscal_year, x.fiscal_period
),

exit_legacy as (
    select
        x.consolidation_group as consolidation_group,
        x.data_area_id as data_area_id,
        x.fiscal_year as fiscal_year,
        x.fiscal_period as fiscal_period,
        {# every holding-through ancestor sold with E (finding 1): nothing is left to refuse #}
        toUInt8(x.method_before = 'full' and x.share_before < 1.0 - 0.00000001
                and coalesce(ec.n_combinations, 0) = 0
                and not (coalesce(ea.all_ancestors, '') != '' and coalesce(ea.ancestors, '') = '')) as no_combination,
        coalesce(ea.ancestors, '') as combination_ancestors
    from exit_dates as x
    left join exit_combination as ec
        on ec.consolidation_group = x.consolidation_group and ec.data_area_id = x.data_area_id
        and ec.fiscal_year = x.fiscal_year and ec.fiscal_period = x.fiscal_period
    left join exit_ancestor_combination as ea
        on ea.consolidation_group = x.consolidation_group and ea.data_area_id = x.data_area_id
        and ea.fiscal_year = x.fiscal_year and ea.fiscal_period = x.fiscal_period
),

exits as (
    select
        x.consolidation_group as consolidation_group,
        x.data_area_id as data_area_id,
        x.fiscal_year as fiscal_year,
        x.fiscal_period as fiscal_period,
        toUInt8(coalesce(c.n_lines, 0) > 0 or coalesce(cf.n_accounts, 0) > 0) as has_carried,
        toUInt8(coalesce(c.has_nci_line, 0) = 1) as carried_nci,
        toUInt8(df.data_area_id != '') as flagged_disposal,
        toUInt8(coalesce(r.n_root, 0) > 0) as has_root,
        coalesce(r.exit_gain_loss_account, '') as exit_gain_loss_account,
        coalesce(r.nci_account, '') as nci_account,
        toUInt8(coalesce(el.no_combination, 0) = 1) as no_combination,
        coalesce(el.combination_ancestors, '') as combination_ancestors
    from {{ ref('gold_ownership_exits') }} as x
    left join root as r
        on r.consolidation_group = x.consolidation_group
    left join carried as c
        on c.consolidation_group = x.consolidation_group and c.data_area_id = x.data_area_id
        and c.fiscal_year = toUInt16(x.fiscal_year) and c.fiscal_period = toUInt16(x.fiscal_period)
    left join ctb_flag as cf
        on cf.consolidation_group = x.consolidation_group and cf.data_area_id = x.data_area_id
        and cf.fiscal_year = toUInt16(x.fiscal_year) and cf.fiscal_period = toUInt16(x.fiscal_period)
    left join disposal_flagged as df
        on df.consolidation_group = x.consolidation_group and df.data_area_id = x.data_area_id
        and df.end_date = x.end_date
    left join exit_legacy as el
        on el.consolidation_group = x.consolidation_group and el.data_area_id = x.data_area_id
        and el.fiscal_year = x.fiscal_year and el.fiscal_period = x.fiscal_period
),

checks as (
    select
        consolidation_group, data_area_id, fiscal_year, fiscal_period,
        field, value, required, is_account
    from exits
    array join
        ['root_row', 'exit_gain_loss_account', 'nci_account', 'is_disposal', 'business_combination', 'held_through'] as field,
        [if(has_root = 1, 'declared', ''), exit_gain_loss_account, nci_account, '',
         'none in this group for the holding that left', combination_ancestors] as value,
        [toUInt8(1), toUInt8(has_root = 1 and has_carried = 1), toUInt8(has_root = 1 and carried_nci = 1), flagged_disposal,
         toUInt8(has_carried = 1 and no_combination = 1 and combination_ancestors = ''),
         toUInt8(has_carried = 1 and no_combination = 1 and combination_ancestors != '')] as required,
        [0, 1, 1, 0, 0, 0] as is_account
),

judged as (
    select
        c.consolidation_group as consolidation_group,
        c.data_area_id as data_area_id,
        c.fiscal_year as fiscal_year,
        c.fiscal_period as fiscal_period,
        c.field as field,
        c.value as declared_value,
        multiIf(
            c.required = 0, '',
            c.field = 'is_disposal', 'is_disposal_without_business_disposal',
            c.field = 'business_combination', 'exit of a partly owned subsidiary with no Business Combination in this group is not implemented: its opening NCI is a topside line that the exit journal cannot derecognise (konsolidat#310)',
            c.field = 'held_through', concat('held through ', c.value, '''s Business Combination; an exit of an indirectly held partly owned entity is not supported yet: the NCI at acquisition is booked on ', c.value, '''s rows, which the exit journal does not read (konsolidat#310)'),
            c.value = '', 'missing',
            c.is_account = 1 and coalesce(ch.main_account_id, '') = '', 'not a posting account of the chart',
            ''
        ) as reason
    from checks as c
    left join chart as ch
        on ch.main_account_id = c.value
)

select
    consolidation_group,
    data_area_id as exited_entity,
    fiscal_year,
    fiscal_period,
    field,
    declared_value,
    reason
from judged
where reason != ''
order by consolidation_group, exited_entity, fiscal_year, fiscal_period, field
