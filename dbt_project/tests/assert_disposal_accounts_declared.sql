-- konsolidat#198 (design §1/§5, row J10; PR #203 review 2): a submitted Business Disposal whose group has not
-- declared an account the disposal journal posts to. gold_business_disposal_journal never assumes an account
-- code (design §1: "dbt never assumes a code"), so an undeclared account either drops the disposal (no root
-- row, no calendar period) or posts to main_account ''. Both are silent; this test stops the build and names
-- them: one row per disposal and field, with the value found and why it is not acceptable. It mirrors
-- assert_acquisition_accounts_declared for the acquisition journal.
-- Fixture: dbt_project/test_fixtures/assert_disposal_accounts_declared.must_flag.sql.
--
-- What is required, and when (design §1 "Required when"; §1a "there are no defaults"):
--   root_row                       the group's root row in epm_gold.consolidation_groups (data_area_id = ''),
--                                  where konsol syncs the accounts; without it nothing else of the group is
--                                  checked (one line says it all)
--   disposal_period                a Regular epm_staging.fiscal_periods row spanning disposal_date
--   disposal_gain_loss_account     always: the balancing line of every disposal journal
--   disposal_proceeds_account      always: the proceeds debit (the account the group settles deal cash through)
--   goodwill_account               always: the goodwill the acquisition booked is derecognised here (a deal
--   fair_value_adjustment_account  with none posts a zero, but the account must still be known)
--   nci_account                    when the disposed entity is held below 100% (konsolidat#310 Q3 B, K1.3): the
--                                  journal derecognises the cumulative NCI (carried_amounts(), line 104)
--   partial_period_treatment       refused, not declared: see below
-- A declared account must also be a Published posting leaf of the chart (silver_main_accounts): the journal
-- would otherwise post to a code the chart does not know.
--
-- Refused by name (row J12; konsolidat#310 Q3 B): a disposal that does not account for the whole holding. Refused when
-- share_disposed_pct + retained_interest_pct differs from the entity's holding (gold_entity_ownership.effective_ownership_pct
-- x 100 at the disposal period, the latest row at or before it): field share_disposed_pct, see "Retained interest" below.
-- K1.3 lifted the refusal of a partly owned subsidiary, and K2.3/K2.5 the outright refusal of a retained interest.
-- A FULL sale of the group's whole holding is accepted for a partly owned subsidiary too (decided 22 Nov 2026 by Deepak Pai, #310 Q3 B):
-- since K1.2 the journal derecognises the cumulative NCI (acquisition + attribution, IFRS 10.B98(a)(ii)) and recycles the
-- group's share of the CTA (IAS 21.48B). A disposal that keeps a stake is judged by the retained-interest checks below
-- (K2.5) and posted by the journal with line 106 (K2.3). Share 100 against a holding of 70 is not a sale of the holding
-- and is refused (fixture .held_below_100).
-- Refused by name (decided 5 Dec 2026 by Deepak Pai, K1.3): a disposal of a PARTLY OWNED subsidiary (holding below 100%)
-- in the middle of a period (disposal_date before the period's end_date) while the root's partial_period_treatment is
-- 'Pro-rate by days'. One more row, field partial_period_treatment:
--   disposal of a partly owned subsidiary mid-period under Pro-rate by days is not implemented until konsolidat#347: the NCI attribution ignores pro-rating
-- The konsol validation refuses it already; this is the warehouse backstop. Fixtures: .pro_rate_mid_period (.must_flag),
-- .pro_rate_period_end (passes).
-- Refused by name (PR #424 review finding 2; chosen under the 5 Nov 2026 standing rule, no silent fallback, NOT Deepak
-- Pai's own pick): a disposal of a PARTLY OWNED subsidiary (holding below 100%) for which the group has no Business
-- Combination dated on or before the disposal date and after the entity's previous disposal in the group, i.e. a
-- legacy subsidiary owned before the first trial balance. Its opening NCI is a topside line (gold_nci_attribution_
-- journal's header) that disposal line 104 does not read, and its pre-TB minority CTA sits in the 100% CTA plug, so
-- the sale would leave NCI on nci_account. One more row, field business_combination:
--   disposal of a partly owned subsidiary with no Business Combination in this group is not implemented: its opening NCI is a topside line that the disposal journal cannot derecognise yet (konsolidat#310)
-- Deriving the topside NCI and its CTA is a separate step. assert_nci_derecognised_on_disposal (ERROR) is the
-- post-condition. Fixture: .legacy_partly_owned.must_flag (partly_owned_full_sale without its Business Combination).
-- Refused by name (PR #424 re-review finding 5; standing rule, NOT Deepak Pai's own pick): a partly owned entity with no
-- Business Combination of its own but held through an ANCESTOR's (the group bought the sub-group S, S holds E). Field
-- held_through, value the ancestor(s):
--   held through <ancestor>'s Business Combination; a disposal of an indirectly held entity is not supported yet: ...
-- It replaces the business_combination row for that case, whose "owned before the first trial balance" reading is
-- wrong there. Fixture: .held_through_parent.must_flag.
-- Refused by name (PR #424 re-review finding 2; standing rule, NOT Deepak Pai's own pick): another Business Disposal
-- of (G, E) in the same period as this disposal, or a Business Combination of (G, E) dated on or after it in that
-- period, other than the acquisition of the holding sold (round 2, finding 3). Refused whether or not a later disposal
-- is posted: date the re-acquisition in a later period.
-- The journals bound their windows by whole periods, so two holdings inside one period cannot be told apart. Field
-- same_period_event, value the documents. Fixtures: .same_period_reacquisition.must_flag (sold 10 Mar, bought back
-- 20 Mar, sold again in June) and .same_date_reacquisition.must_flag (bought back on the sale date, no second
-- sale). A bare exit ends a stint as a disposal does (round 3, finding 2): .reacquired_after_bare_exit (BC1, a bare
-- exit, then BC2 and the disposal on one day) passes. The previous-disposal branch of the legacy refusal: .reacquired_after_disposal (passes)
-- and .reacquired_without_combination.must_flag (PR #424 re-review finding 3).
-- Also refused by name (konsol#117 pair 3, row K3): a disposal of an interest in a joint operation, i.e. the entity's
-- ownership_periods (the row covering the disposal date) or its latest gold_entity_ownership row at or before the disposal period say 'proportional'. One more
-- row, field consolidation_method (so a joint operation held below 100% shows both rows):
--   disposal of an interest in a joint operation (consolidation_method proportional) is not implemented: end the Ownership Period instead
-- Fixture: .joint_operation.must_flag (expects 2 rows, the holding row and this one).
-- Likewise a disposal of an entity held at the equity method (an associate) at the disposal date, in the deal's group
-- (konsolidat#310 K2.4c; standing rule, refuse/report principle, NOT Deepak Pai's pick): field consolidation_method,
-- value equity. The journal reads carried_amounts(include_equity_method=false), so it would derecognise nothing and book
-- the proceeds as gain. A 'full' subsidiary that keeps an equity stake is unaffected: its holding at the date is 'full'.
-- Fixture: .equity_holding.must_flag.
-- An entity with no ownership row at all is taken as held at 100%. One row per such disposal, whatever the root row
-- declares. Fixtures: .partial_share, .held_below_100, .partly_owned_nci_blank (.must_flag); .partly_owned_full_sale passes.
--
-- Retained interest (konsolidat#310 K2.5; decided 5 Dec 2026 by Deepak Pai): a disposal that keeps a stake is judged,
-- no longer refused outright. One row per problem, each with its field, the value found and the reason:
--   share_disposed_pct          share disposed + retained interest must equal the holding at the disposal date (the
--                               tolerance of the whole-holding check; retained 0 gives the old rule). Fixtures:
--                               .partial_share (retained 0), .retained_share_mismatch (both .must_flag)
--   retained_interest_method    retained > 0 with a method other than 'equity' or 'none', or a method declared with
--                               retained 0. Fixtures: .retained_method_invalid, .retained_method_without_stake
--   retained_interest_account   retained > 0 and the group root's retained_interest_account is blank ('missing') or not a
--                               Published posting account of the chart. The stake posts there for the equity method and
--                               IFRS 9 alike (decided 5 Dec 2026). Fixtures: .retained_account_blank,
--                               .retained_account_not_posting
--   partial_period_treatment    the #347 refusal above, also when a stake is kept. Fixture: .pro_rate_retained_mid_period
--   retained_equity_descendants a stake kept at 'equity' in an entity that holds another entity at the equity method
--                               at the disposal date: a consolidation_ancestry path through the disposed entity whose
--                               every link below it is held then, by its own owner, at a method other than 'none'
--                               (review round 2, finding 3; a link with no Ownership Period at all counts as held), and
--                               at least one of those links at 'equity'. Standing rule, refuse/report principle; not
--                               Deepak Pai's pick (K2.3 review finding 1). Such a descendant is an associate before
--                               and after the sale, so no exit takes out the EQ_INVEST the group carried for it, while
--                               line 106 values the disposed entity with it inside: a double count.
--                               konsolidat#310 K2.4f narrowed it to that case: a descendant held line by line ('full' or
--                               'proportional' links) steps to 'equity' after the sale, and since K2.4d that step is an
--                               exit (macros/ownership_exits.sql), so its balances leave through the exit journal, as
--                               they do for a stake kept at 'none'. Fixtures: .retained_equity_descendant_equity.must_flag;
--                               .retained_equity_with_descendants (refused before K2.4f), .retained_none_with_descendants,
--                               .retained_equity_descendant_transferred, .retained_equity_descendant_none (pass)
--   retained_equity_other_path  a descendant held through the disposed entity on a held path that is also held on a path
--                               without it, or whose method is declared the day after the sale: it does not step to
--                               equity, so the share held through the disposed entity would be counted twice (konsolidat#310
--                               K2.4 review, finding 2; standing rule, NOT Deepak Pai's pick). Fixture:
--                               .retained_equity_multipath.must_flag
--   retained_equity_to_none     the stake kept at 'equity' later moves to 'none' with the holding kept: not implemented
--                               until konsolidat#436 (IAS 28.22 remeasurement; K2.4 review, finding 3; standing rule,
--                               NOT Deepak Pai's pick). Fixtures: .retained_equity_then_none.must_flag;
--                               .retained_equity_then_none_after_event (a later event bounds it; passes)
-- Valid case that passes: .retained_stake. Not checked: a conflicting root method declaration, because the root declares
-- no method (retained_interest_method lives on the disposal alone).
-- Not checked here: the acquisition journal's accounts and policies are assert_acquisition_accounts_declared's.
with root as (
    select
        consolidation_group,
        count() as n_root,
        any(goodwill_account) as goodwill_account,
        any(fair_value_adjustment_account) as fair_value_adjustment_account,
        any(nci_account) as nci_account,
        any(disposal_proceeds_account) as disposal_proceeds_account,
        any(disposal_gain_loss_account) as disposal_gain_loss_account,
        any(partial_period_treatment) as partial_period_treatment,
        any(retained_interest_account) as retained_interest_account
    from {{ source('epm_gold', 'consolidation_groups') }}
    where data_area_id = ''
    group by consolidation_group
),

-- the calendar period holding the disposal date, as the journal finds it (span, never month)
deal_period as (
    select
        bd.name as deal,
        count() as n_periods,
        max(fp.end_date) as period_end
    from {{ source('epm_staging', 'business_disposals') }} as bd
    cross join {{ source('epm_staging', 'fiscal_periods') }} as fp
    where {{ deal_period_holds('fp', 'bd.disposal_date') }}
    group by bd.name
),

-- the entity's holding at the disposal period: the latest gold_entity_ownership row at or before it, in percent
deal_holding as (
    select
        bd.name as deal,
        argMax(eo.effective_ownership_pct, toUInt32(eo.fiscal_year) * 1000 + eo.fiscal_period) * 100.0 as holding_pct,
        argMax(eo.consolidation_method, toUInt32(eo.fiscal_year) * 1000 + eo.fiscal_period) as holding_method
    from {{ source('epm_staging', 'business_disposals') }} as bd
    cross join {{ source('epm_staging', 'fiscal_periods') }} as fp
    inner join {{ ref('gold_entity_ownership') }} as eo
        on eo.consolidation_group = bd.consolidation_group
        and eo.data_area_id = bd.disposed_entity
    where {{ deal_period_holds('fp', 'bd.disposal_date') }}
      and toUInt32(eo.fiscal_year) * 1000 + eo.fiscal_period <= toUInt32(fp.fiscal_year) * 1000 + fp.fiscal_period
    group by bd.name
),

-- the disposed holding's method from epm_staging.ownership_periods (konsol#117 pair 3 review, finding B): a
-- proportional period of the entity, any owner, that has started by the disposal date and still runs at the first day of the
-- fiscal period before the disposal's (the period the disposal ends or links, or one ended within the previous period). gold_entity_ownership's argMax alone misses an entity with no
-- trial-balance row yet and a joint operation inside a sub-group held at equity.
disposal_window as (
    select
        d.name as deal,
        min(cur.start_date) as cur_start,
        countIf(prev.period_type = 'Regular' and prev.end_date = subtractDays(cur.start_date, 1)) as n_prev,
        minIf(prev.start_date, prev.period_type = 'Regular') as prev_start
    from {{ source('epm_staging', 'business_disposals') }} as d
    cross join {{ source('epm_staging', 'fiscal_periods') }} as cur
    left join {{ source('epm_staging', 'fiscal_periods') }} as prev
        on prev.end_date = subtractDays(cur.start_date, 1)
    where {{ deal_period_holds('cur', 'd.disposal_date') }}
    group by d.name
),

disposal_joint as (
    select
        bd.name as deal,
        toUInt8(count() > 0) as is_joint_operation
    from {{ source('epm_staging', 'business_disposals') }} as bd
    inner join {{ source('epm_staging', 'ownership_periods') }} as op
        on op.consolidation_group = bd.consolidation_group
        and op.data_area_id = bd.disposed_entity
    inner join disposal_window as w
        on w.deal = bd.name
    where op.consolidation_method = 'proportional'
      and op.effective_date <= bd.disposal_date
      and op.end_date >= if(w.n_prev > 0, w.prev_start, w.cur_start)
    group by bd.name
),

-- PR #424 review finding 2: whether the holding being sold was acquired by a Business Combination of this group: one
-- dated on or before the disposal date and after the previous disposal of the same entity in the group (a holding
-- re-acquired after a disposal needs its own). No previous disposal reads 1970-01-01 (ifNull, either join_use_nulls).
previous_disposal as (
    select
        d.name as deal,
        max(p.disposal_date) as previous_disposal_date
    from {{ source('epm_staging', 'business_disposals') }} as d
    inner join {{ source('epm_staging', 'business_disposals') }} as p
        on p.consolidation_group = d.consolidation_group
        and p.disposed_entity = d.disposed_entity
    where p.disposal_date < d.disposal_date
    group by d.name
),

deal_combination as (
    select
        bd.name as deal,
        toUInt8(count() > 0) as has_combination
    from {{ source('epm_staging', 'business_disposals') }} as bd
    inner join {{ source('epm_staging', 'business_combinations') }} as bc
        on bc.consolidation_group = bd.consolidation_group
        and bc.acquired_entity = bd.disposed_entity
    left join previous_disposal as pd
        on pd.deal = bd.name
    where bc.acquisition_date <= bd.disposal_date
      and bc.acquisition_date > ifNull(pd.previous_disposal_date, toDate('1970-01-01'))
    group by bd.name
),

-- PR #424 re-review finding 5 (chosen under the 5 Nov 2026 standing rule, NOT Deepak Pai's own pick): an entity held
-- through an ANCESTOR's Business Combination in this group (the group bought the sub-group S, and S holds E). The
-- ancestors are E's chain in consolidation_ancestry (link_data_area_id other than E). Such a disposal stays refused,
-- but by its own row (field held_through), not as a legacy subsidiary: the NCI at acquisition sits on the ancestor's
-- rows, which line 104 does not read.
deal_ancestor_combination as (
    select
        bd.name as deal,
        arrayStringConcat(arraySort(groupUniqArray(bc.acquired_entity)), ', ') as ancestors
    from {{ source('epm_staging', 'business_disposals') }} as bd
    inner join {{ source('epm_staging', 'consolidation_ancestry') }} as a
        on a.consolidation_group = bd.consolidation_group
        and a.data_area_id = bd.disposed_entity
    inner join {{ source('epm_staging', 'business_combinations') }} as bc
        on bc.consolidation_group = bd.consolidation_group
        and bc.acquired_entity = a.link_data_area_id
    where a.link_data_area_id != bd.disposed_entity
      and a.link_data_area_id != ''
      and bc.acquisition_date <= bd.disposal_date
    group by bd.name
),

-- konsolidat#310 K2.3 review finding 1 (standing rule, refuse/report principle; not Deepak Pai's pick): the entities a
-- disposed entity E holds at the disposal date, for a stake kept at 'equity'. Review round 2, finding 3: judged by
-- the chain through E, never by any period the descendant D has. For each consolidation_ancestry path to D that passes
-- through E, every link BELOW E (link_depth greater than E's) must be held at the disposal date by an Ownership Period
-- of that link (consolidation_group = link_group, data_area_id = link_data_area_id, owner_group/owner_data_area_id =
-- the link's owner) covering the date at a method other than 'none'. D counts when one such path is held throughout.
-- A link with no Ownership Period at all still counts as held (an unrecorded gap, as before; assert_ownership_chain_
-- complete names it). Not refused: D transferred to another owner before the sale (.retained_equity_descendant_
-- transferred), an indirect link below E that ended before it, D held at 'none' (.retained_equity_descendant_none).
-- konsolidat#310 K2.4f: D counts only when one of those held links is at 'equity' (link_equity): D is an associate
-- already and does not step to equity, so no exit takes it out. Every link 'full' or 'proportional': D's step to
-- equity after the sale is an exit (K2.4d), not refused (.retained_equity_with_descendants).
retained_equity_links as (
    select
        bd.name as deal,
        a.data_area_id as descendant,
        a.path_id as path_id,
        a.link_group as link_group,
        a.link_data_area_id as link_data_area_id,
        a.link_owner_group as link_owner_group,
        a.link_owner_data_area_id as link_owner_data_area_id,
        bd.disposal_date as disposal_date
    from {{ source('epm_staging', 'business_disposals') }} as bd
    inner join {{ source('epm_staging', 'consolidation_ancestry') }} as e
        on e.consolidation_group = bd.consolidation_group
        and e.link_data_area_id = bd.disposed_entity
    inner join {{ source('epm_staging', 'consolidation_ancestry') }} as a
        on a.consolidation_group = e.consolidation_group
        and a.data_area_id = e.data_area_id
        and a.path_id = e.path_id
    where e.data_area_id != bd.disposed_entity
      and e.data_area_id != ''
      and a.link_depth > e.link_depth
      and toFloat64(bd.retained_interest_pct) > 0.0
      and bd.retained_interest_method = 'equity'
),

retained_equity_link_held as (
    select
        l.deal as deal,
        l.descendant as descendant,
        l.path_id as path_id,
        l.link_group as link_group,
        l.link_data_area_id as link_data_area_id,
        l.link_owner_group as link_owner_group,
        l.link_owner_data_area_id as link_owner_data_area_id,
        {# join_use_nulls = 0: a miss reads op.data_area_id '', so only matched periods are counted #}
        toUInt8(countIf(op.data_area_id != '') = 0
                or countIf(op.data_area_id != '' and op.effective_date <= l.disposal_date
                           and op.end_date >= l.disposal_date and op.consolidation_method != 'none') > 0) as held,
        {# K2.4f: this link is held at the equity method at the disposal date #}
        toUInt8(countIf(op.data_area_id != '' and op.effective_date <= l.disposal_date
                        and op.end_date >= l.disposal_date and op.consolidation_method = 'equity') > 0) as link_equity
    from retained_equity_links as l
    left join {{ source('epm_staging', 'ownership_periods') }} as op
        on op.consolidation_group = l.link_group
        and op.data_area_id = l.link_data_area_id
        and op.owner_group = l.link_owner_group
        and op.owner_data_area_id = l.link_owner_data_area_id
    group by l.deal, l.descendant, l.path_id, l.link_group, l.link_data_area_id, l.link_owner_group,
             l.link_owner_data_area_id
),

retained_equity_descendants as (
    select
        deal,
        arrayStringConcat(arraySort(groupUniqArray(descendant)), ', ') as descendants
    from (
        select deal, descendant, path_id, min(held) as path_held, max(link_equity) as path_equity
        from retained_equity_link_held
        group by deal, descendant, path_id
    )
    where path_held = 1 and path_equity = 1
    group by deal
),

-- konsolidat#310 K2.4 review, finding 2 (standing rule, refuse/report principle; NOT Deepak Pai's pick): a descendant D
-- held through E on a path held at the disposal date (retained_equity_link_held, any method) that is ALSO held without
-- E, or whose method is declared. Either way D does not step to equity after the sale: the weakest link through E no
-- longer decides its method, so no exit takes it out (K2.4d), while line 106 values E with E's share of D inside it.
-- The share held through E would be counted twice. Refused, field retained_equity_other_path:
--   other path   a consolidation_ancestry path of D in the group with no link on E, whose every link is held at the
--                disposal date by its own Ownership Period at a method other than 'none' (no Ownership Period at all
--                counts as held, as above);
--   declaration  a consolidation_method_declarations row for (G, D) in force the day after the disposal date.
-- Fixture: .retained_equity_multipath.must_flag (ZZRU 60% direct, 40% through ZZRT); .retained_equity_with_descendants
-- (one path) passes.
retained_descendant_candidates as (
    select distinct deal, descendant
    from (
        select deal, descendant, path_id, min(held) as path_held
        from retained_equity_link_held
        group by deal, descendant, path_id
    )
    where path_held = 1
),

retained_descendant_links as (
    select distinct
        bd.name as deal,
        bd.disposed_entity as disposed_entity,
        bd.disposal_date as disposal_date,
        a.data_area_id as descendant,
        a.path_id as path_id,
        a.link_group as link_group,
        a.link_data_area_id as link_data_area_id,
        a.link_owner_group as link_owner_group,
        a.link_owner_data_area_id as link_owner_data_area_id
    from {{ source('epm_staging', 'business_disposals') }} as bd
    inner join retained_descendant_candidates as c
        on c.deal = bd.name
    inner join {{ source('epm_staging', 'consolidation_ancestry') }} as a
        on a.consolidation_group = bd.consolidation_group
        and a.data_area_id = c.descendant
),

retained_descendant_link_held as (
    select
        l.deal as deal,
        l.descendant as descendant,
        l.path_id as path_id,
        toUInt8(l.link_data_area_id = l.disposed_entity) as on_disposed,
        {# join_use_nulls = 0: a miss reads op.data_area_id '', so only matched periods are counted #}
        toUInt8(countIf(op.data_area_id != '') = 0
                or countIf(op.data_area_id != '' and op.effective_date <= l.disposal_date
                           and op.end_date >= l.disposal_date and op.consolidation_method != 'none') > 0) as held
    from retained_descendant_links as l
    left join {{ source('epm_staging', 'ownership_periods') }} as op
        on op.consolidation_group = l.link_group
        and op.data_area_id = l.link_data_area_id
        and op.owner_group = l.link_owner_group
        and op.owner_data_area_id = l.link_owner_data_area_id
    group by l.deal, l.descendant, l.path_id, l.disposed_entity, l.disposal_date, l.link_group, l.link_data_area_id,
             l.link_owner_group, l.link_owner_data_area_id
),

retained_descendant_other_path as (
    select distinct deal, descendant
    from (
        select deal, descendant, path_id, min(held) as path_held, max(on_disposed) as via_disposed
        from retained_descendant_link_held
        group by deal, descendant, path_id
    )
    where path_held = 1 and via_disposed = 0

    union all

    select distinct c.deal, c.descendant
    from retained_descendant_candidates as c
    inner join {{ source('epm_staging', 'business_disposals') }} as bd
        on bd.name = c.deal
    inner join {{ source('epm_staging', 'consolidation_method_declarations') }} as md
        on md.consolidation_group = bd.consolidation_group
        and md.data_area_id = c.descendant
    where md.effective_date <= addDays(bd.disposal_date, 1)
      and md.end_date > bd.disposal_date
),

retained_equity_other_paths as (
    select
        deal,
        arrayStringConcat(arraySort(groupUniqArray(descendant)), ', ') as descendants
    from retained_descendant_other_path
    group by deal
),

-- konsolidat#310 K2.4 review, finding 3 (standing rule, refuse/report principle; NOT Deepak Pai's pick): the stake kept at
-- 'equity' later moves to 'none' with the holding kept (influence lost). An Ownership Period of the disposed entity E at
-- 'equity' that starts after this disposal and ends before E's next Business Disposal or Business Combination in the group
-- (K2.4 re-review, finding 3: a move to 'none' after a later event is that event's),
-- whose end is picked up the next day by an Ownership Period of the same owner at 'none'. E is then not live, so its
-- equity exit (gold_ownership_exit_journal line 105, K2.4b) would reverse the whole stake booked on line 106 as well as
-- EQ_INVEST, where a stake kept at 'none' from the start keeps its carrying amount (fixture D3). The IAS 28.22
-- remeasurement this needs is not designed: konsolidat#436. Judged here, on the disposal, because the disposal booked
-- the stake and the message names the document to change; assert_exit_derecognises_carried reports amounts per account,
-- with no column for a reason. Field retained_equity_to_none, value the dates. The remedy named is to end the 'equity'
-- Ownership Period: a Business Disposal of an entity held at 'equity' is refused (consolidation_method above).
-- Fixtures: .retained_equity_then_none.must_flag; .retained_equity_then_none_after_event (passes).
retained_next_event as (
    select bd.name as deal, min(ev.event_date) as next_event_date
    from {{ source('epm_staging', 'business_disposals') }} as bd
    inner join (
        select consolidation_group, disposed_entity as data_area_id, disposal_date as event_date
        from {{ source('epm_staging', 'business_disposals') }}
        union all
        select consolidation_group, acquired_entity, acquisition_date
        from {{ source('epm_staging', 'business_combinations') }}
    ) as ev
        on ev.consolidation_group = bd.consolidation_group
        and ev.data_area_id = bd.disposed_entity
    where ev.event_date > bd.disposal_date
    group by bd.name
),

retained_equity_to_none as (
    select
        bd.name as deal,
        arrayStringConcat(arraySort(groupUniqArray(concat('equity until ', toString(eq.end_date), ', none from ',
                                                          toString(nn.effective_date)))), '; ') as moves
    from {{ source('epm_staging', 'business_disposals') }} as bd
    inner join {{ source('epm_staging', 'ownership_periods') }} as eq
        on eq.consolidation_group = bd.consolidation_group
        and eq.data_area_id = bd.disposed_entity
    inner join {{ source('epm_staging', 'ownership_periods') }} as nn
        on nn.consolidation_group = eq.consolidation_group
        and nn.data_area_id = eq.data_area_id
        and nn.owner_group = eq.owner_group
        and nn.owner_data_area_id = eq.owner_data_area_id
    {# join_use_nulls = 0: no later event reads next_event_date 1970-01-01, i.e. none #}
    left join retained_next_event as ne
        on ne.deal = bd.name
    where bd.retained_interest_method = 'equity'
      and toFloat64(bd.retained_interest_pct) > 0.0
      and eq.consolidation_method = 'equity'
      and eq.effective_date > bd.disposal_date
      {# K2.4 re-review, finding 3: the 'equity' period ends before the next event; a move to 'none' after a later
         event is that event's (fixture .retained_equity_then_none_after_event) #}
      and (ne.deal = '' or eq.end_date < ne.next_event_date)
      and nn.consolidation_method = 'none'
      and nn.effective_date = addDays(eq.end_date, 1)
    group by bd.name
),

-- PR #424 re-review finding 2 (chosen under the 5 Nov 2026 standing rule, NOT Deepak Pai's own pick): another
-- derecognition or a re-acquisition of (G, E) in the SAME period as this disposal. The disposal and exit journals
-- bound what they reverse by whole periods (disposal_window_starts(): from the period after the previous disposal),
-- so inside one period they cannot tell the holdings apart: a holding bought back after this disposal in its own
-- period is never read by the next disposal, and its NCI at acquisition would stay on nci_account. Refused by name on
-- this disposal: another Business Disposal of (G, E) in the same period (either order), or a Business Combination of
-- (G, E) dated on or after this disposal in the same period (round 2, finding 3: on the date too), other than the
-- acquisition of the holding sold (stint_acquisition). Refused whether or not a later disposal is posted. ord = fiscal_year x 1000 + fiscal_period, the Regular period
-- holding the date (deal_period_holds(), lowest tuple), as the journal finds it.
deal_ord as (
    select
        bd.name as deal,
        any(bd.consolidation_group) as consolidation_group,
        any(bd.disposed_entity) as disposed_entity,
        any(bd.disposal_date) as disposal_date,
        min(toUInt32(fp.fiscal_year) * 1000 + toUInt32(fp.fiscal_period)) as ord
    from {{ source('epm_staging', 'business_disposals') }} as bd
    cross join {{ source('epm_staging', 'fiscal_periods') }} as fp
    where {{ deal_period_holds('fp', 'bd.disposal_date') }}
    group by bd.name
),

combination_ord as (
    select
        bc.name as combination,
        any(bc.consolidation_group) as consolidation_group,
        any(bc.acquired_entity) as acquired_entity,
        any(bc.acquisition_date) as acquisition_date,
        min(toUInt32(fp.fiscal_year) * 1000 + toUInt32(fp.fiscal_period)) as ord
    from {{ source('epm_staging', 'business_combinations') }} as bc
    cross join {{ source('epm_staging', 'fiscal_periods') }} as fp
    where {{ deal_period_holds('fp', 'bc.acquisition_date') }}
    group by bc.name
),

{# PR #424 re-review round 3, finding 2: a bare exit of (G, E) ends a stint too, as exit_stint_start in
   assert_exit_accounts_declared reads it: the exit's date is its end_date, or the end of its period P when no end
   date caused it. The latest such date before this disposal; none reads 1970-01-01 (ifNull, either join_use_nulls). #}
previous_exit as (
    select
        bd.name as deal,
        max(ifNull(x.end_date, pe.period_end)) as previous_exit_date
    from {{ source('epm_staging', 'business_disposals') }} as bd
    inner join {{ ref('gold_ownership_exits') }} as x
        on x.consolidation_group = bd.consolidation_group
        and x.data_area_id = bd.disposed_entity
    inner join (
        select toUInt16(fiscal_year) as fiscal_year, toUInt16(fiscal_period) as fiscal_period, max(end_date) as period_end
        from {{ source('epm_staging', 'fiscal_periods') }}
        group by fiscal_year, fiscal_period
    ) as pe
        on pe.fiscal_year = toUInt16(x.fiscal_year) and pe.fiscal_period = toUInt16(x.fiscal_period)
    where ifNull(x.end_date, pe.period_end) < bd.disposal_date
    group by bd.name
),

{# PR #424 re-review round 2, finding 3: the acquisition of the holding this disposal sells (the earliest Business
   Combination of (G, E) after the stint began and on or before this disposal) is not a re-acquisition, so a
   re-acquisition dated ON the disposal date is caught (>=) without naming it. The stint begins after the later of
   the previous disposal and the previous bare exit (round 3, finding 2). join_use_nulls = 0: a miss reads ''. #}
stint_acquisition as (
    select
        bd.name as deal,
        argMin(bc.name, (bc.acquisition_date, bc.name)) as combination
    from {{ source('epm_staging', 'business_disposals') }} as bd
    inner join {{ source('epm_staging', 'business_combinations') }} as bc
        on bc.consolidation_group = bd.consolidation_group
        and bc.acquired_entity = bd.disposed_entity
    left join previous_disposal as pd
        on pd.deal = bd.name
    left join previous_exit as px
        on px.deal = bd.name
    where bc.acquisition_date <= bd.disposal_date
      and bc.acquisition_date > greatest(ifNull(pd.previous_disposal_date, toDate('1970-01-01')),
                                         ifNull(px.previous_exit_date, toDate('1970-01-01')))
    group by bd.name
),

same_period_events as (
    select deal, arrayStringConcat(arraySort(groupUniqArray(event)), '; ') as events
    from (
        select d.deal as deal, concat('Business Disposal ', o.deal, ' on ', toString(o.disposal_date)) as event
        from deal_ord as d
        inner join deal_ord as o
            on o.consolidation_group = d.consolidation_group
            and o.disposed_entity = d.disposed_entity
            and o.ord = d.ord
        where o.deal != d.deal

        union all

        select d.deal as deal, concat('Business Combination ', c.combination, ' on ', toString(c.acquisition_date)) as event
        from deal_ord as d
        inner join combination_ord as c
            on c.consolidation_group = d.consolidation_group
            and c.acquired_entity = d.disposed_entity
            and c.ord = d.ord
        left join stint_acquisition as sa
            on sa.deal = d.deal
        where c.acquisition_date >= d.disposal_date
          and c.combination != sa.combination
    )
    group by deal
),

deals_base as (
    select
        bd.name as deal,
        bd.consolidation_group as consolidation_group,
        bd.disposed_entity as disposed_entity,
        bd.disposal_date as disposal_date,
        toFloat64(bd.share_disposed_pct) as share_disposed_pct,
        toFloat64(bd.retained_interest_pct) as retained_interest_pct,
        bd.retained_interest_method as retained_interest_method,
        toUInt64(coalesce(dp.n_periods, 0)) as n_periods,
        dp.period_end as period_end,
        -- no ownership row: taken as held at 100%, so a share below 100 is still refused
        if(dh.deal = '', 100.0, dh.holding_pct) as holding_pct,
        toUInt8(dh.holding_method = 'proportional' or dj.is_joint_operation = 1) as is_joint_operation,
        toUInt8(dh.holding_method = 'equity') as is_equity_method,
        toUInt8(ifNull(dc.has_combination, 0) = 1) as has_combination,
        ifNull(da.ancestors, '') as combination_ancestors,
        ifNull(se.events, '') as same_period_events,
        ifNull(rd.descendants, '') as retained_equity_descendants,
        ifNull(ro.descendants, '') as retained_equity_other_path,
        ifNull(rn.moves, '') as retained_equity_to_none
    from {{ source('epm_staging', 'business_disposals') }} as bd
    left join deal_period as dp
        on dp.deal = bd.name
    left join deal_holding as dh
        on dh.deal = bd.name
    left join disposal_joint as dj
        on dj.deal = bd.name
    left join deal_combination as dc
        on dc.deal = bd.name
    left join deal_ancestor_combination as da
        on da.deal = bd.name
    left join same_period_events as se
        on se.deal = bd.name
    left join retained_equity_descendants as rd
        on rd.deal = bd.name
    left join retained_equity_other_paths as ro
        on ro.deal = bd.name

    left join retained_equity_to_none as rn
        on rn.deal = bd.name
),

chart as (
    select main_account_id
    from {{ ref('silver_main_accounts') }}
    where main_account_id != ''
    group by main_account_id
),

-- one row per disposal with everything the checks read; a join miss reads '' / 0 under either join_use_nulls
deals as (
    select
        d.deal as deal,
        d.consolidation_group as consolidation_group,
        d.disposed_entity as disposed_entity,
        d.disposal_date as disposal_date,
        d.share_disposed_pct as share_disposed_pct,
        d.retained_interest_pct as retained_interest_pct,
        d.retained_interest_method as retained_interest_method,
        d.n_periods as n_periods,
        d.period_end as period_end,
        -- K2.5 check 1: what is sold plus what is kept is the holding (retained 0 is the old whole-holding test)
        toUInt8(abs(d.share_disposed_pct + d.retained_interest_pct - d.holding_pct) > 0.000001) as is_refused,
        -- K2.5 check 2: a stake kept needs method 'equity' or 'none'; a method with no stake kept is a contradiction
        toUInt8((d.retained_interest_pct > 0.0 and d.retained_interest_method not in ('equity', 'none'))
                or (d.retained_interest_pct <= 0.0 and d.retained_interest_method != '')) as is_retained_method_refused,
        toUInt8(d.holding_pct < 100.0 - 0.000001) as is_partly_owned,
        d.holding_pct as holding_pct,
        d.is_joint_operation as is_joint_operation,
        d.is_equity_method as is_equity_method,
        d.has_combination as has_combination,
        toUInt8(d.holding_pct < 100.0 - 0.000001 and d.has_combination = 0
                and d.combination_ancestors = '') as is_partly_owned_legacy,
        toUInt8(d.holding_pct < 100.0 - 0.000001 and d.has_combination = 0
                and d.combination_ancestors != '') as is_held_through,
        d.combination_ancestors as combination_ancestors,
        d.same_period_events as same_period_events,
        d.retained_equity_descendants as retained_equity_descendants,
        d.retained_equity_other_path as retained_equity_other_path,
        d.retained_equity_to_none as retained_equity_to_none,
        toUInt8(d.holding_pct < 100.0 - 0.000001
                and d.n_periods > 0
                and d.disposal_date < d.period_end
                and coalesce(r.partial_period_treatment, '') = 'Pro-rate by days') as is_partly_owned_prorated,
        toUInt8(coalesce(r.n_root, 0) > 0) as has_root,
        coalesce(r.goodwill_account, '') as goodwill_account,
        coalesce(r.fair_value_adjustment_account, '') as fair_value_adjustment_account,
        coalesce(r.nci_account, '') as nci_account,
        coalesce(r.disposal_proceeds_account, '') as disposal_proceeds_account,
        coalesce(r.disposal_gain_loss_account, '') as disposal_gain_loss_account,
        coalesce(r.partial_period_treatment, '') as partial_period_treatment,
        coalesce(r.retained_interest_account, '') as retained_interest_account,
        toUInt8(d.retained_interest_pct > 0.0 and coalesce(r.n_root, 0) > 0) as retained_account_needed
    from deals_base as d
    left join root as r
        on r.consolidation_group = d.consolidation_group
),

-- one row per disposal and field: what is declared and whether the disposal needs it
checks as (
    select
        deal,
        consolidation_group,
        disposed_entity,
        disposal_date,
        field,
        value,
        required,
        is_account,
        is_refusal
    from deals
    array join
        ['root_row', 'disposal_period',
         'disposal_gain_loss_account', 'disposal_proceeds_account',
         'goodwill_account', 'fair_value_adjustment_account', 'nci_account',
         'share_disposed_pct', 'partial_period_treatment', 'consolidation_method', 'consolidation_method', 'business_combination',
         'held_through', 'same_period_event',
         'retained_interest_method', 'retained_interest_account', 'retained_equity_descendants',
         'retained_equity_other_path', 'retained_equity_to_none'] as field,
        [if(has_root = 1, 'declared', ''), if(n_periods > 0, 'declared', ''),
         disposal_gain_loss_account, disposal_proceeds_account,
         goodwill_account, fair_value_adjustment_account, nci_account,
         concat(toString(share_disposed_pct), ' disposed of a holding of ', toString(round(holding_pct, 4)), ', ', toString(retained_interest_pct), ' retained'),
         partial_period_treatment,
         if(is_joint_operation = 1, 'proportional', 'not proportional'),
         if(is_equity_method = 1, 'equity', 'not equity'),
         if(has_combination = 1, 'declared', 'none in this group for the holding sold'),
         combination_ancestors,
         same_period_events,
         if(retained_interest_method = '', '(blank)', retained_interest_method),
         retained_interest_account,
         retained_equity_descendants,
         retained_equity_other_path,
         retained_equity_to_none] as value,
        [toUInt8(1), toUInt8(1),
         has_root, has_root,
         has_root, has_root,
         toUInt8(has_root = 1 and is_partly_owned = 1),
         is_refused,
         is_partly_owned_prorated,
         is_joint_operation,
         is_equity_method,
         is_partly_owned_legacy,
         is_held_through,
         toUInt8(same_period_events != ''),
         is_retained_method_refused,
         retained_account_needed,
         toUInt8(retained_equity_descendants != ''),
         toUInt8(retained_equity_other_path != ''),
         toUInt8(retained_equity_to_none != '')] as required,
        [0, 0,
         1, 1,
         1, 1, 1,
         0, 0, 0, 0, 0, 0, 0,
         0, 1, 0, 0, 0] as is_account,
        -- the partly-owned / partial-disposal refusal (row J12): the value is present, the disposal is still refused
        [0, 0,
         0, 0,
         0, 0, 0,
         1, 1, 1, 1, 1, 1, 1,
         1, 0, 1, 1, 1] as is_refusal
),

judged as (
    select
        c.deal as deal,
        c.consolidation_group as consolidation_group,
        c.disposed_entity as disposed_entity,
        c.disposal_date as disposal_date,
        c.field as field,
        c.value as declared_value,
        multiIf(
            c.required = 0, '',
            c.is_refusal = 1 and c.field = 'consolidation_method' and c.value = 'equity', 'disposal of an interest in an associate (consolidation_method equity) is not implemented until konsolidat#310 K2.4: the disposal journal derecognises neither the equity-method investment nor a kept stake, so the proceeds would book as pure gain. End the Ownership Period instead',
            c.is_refusal = 1 and c.field = 'consolidation_method', 'disposal of an interest in a joint operation (consolidation_method proportional) is not implemented: end the Ownership Period instead',
            c.is_refusal = 1 and c.field = 'business_combination', 'disposal of a partly owned subsidiary with no Business Combination in this group is not implemented: its opening NCI is a topside line that the disposal journal cannot derecognise yet (konsolidat#310)',
            c.is_refusal = 1 and c.field = 'held_through', concat('held through ', c.value, '''s Business Combination; a disposal of an indirectly held entity is not supported yet: the NCI at acquisition is booked on ', c.value, '''s rows, which the disposal journal does not read (konsolidat#310)'),
            c.is_refusal = 1 and c.field = 'same_period_event', concat(c.value, ' falls in the same period as this disposal: the disposal and exit journals count in whole periods, so they cannot tell two holdings of one entity apart inside one period, and a later derecognition would miss the NCI of the holding re-acquired there. This disposal is refused whether or not a later disposal is posted: date the re-acquisition, or the other disposal, in a later period (konsolidat#310)'),
            c.is_refusal = 1 and c.field = 'partial_period_treatment', 'disposal of a partly owned subsidiary mid-period under Pro-rate by days is not implemented until konsolidat#347: the NCI attribution ignores pro-rating',
            c.is_refusal = 1 and c.field = 'retained_equity_descendants', concat('a stake kept at the equity method in an entity that holds ', c.value, ' at the equity method is not supported: ', c.value, ' is an associate before and after the sale, so no exit takes out what the group carried for it, while line 106 already values the stake with ', c.value, ' inside it, so it would be counted twice (konsolidat#310 K2.4f). Keep the stake at ''none'' (IFRS 9)'),
            c.is_refusal = 1 and c.field = 'retained_equity_other_path', concat('a stake kept at the equity method in an entity through which the group also holds ', c.value, ', while ', c.value, ' is held on another path or has a declared method, is not supported: ', c.value, ' does not step to equity after the sale, so no exit takes it out, while line 106 values the stake with the disposed entity''s share of ', c.value, ' inside it, so that share would be counted twice (konsolidat#310 K2.4 review, finding 2). Keep the stake at ''none'' (IFRS 9)'),
            c.is_refusal = 1 and c.field = 'retained_equity_to_none', concat('the stake kept at the equity method moves to ''none'' with the holding kept (', c.value, '): an associate whose influence is lost while the stake is kept is not implemented until konsolidat#436. Its exit would reverse the whole stake booked on line 106 as well as EQ_INVEST, where a stake kept at ''none'' keeps its carrying amount; the IAS 28.22 remeasurement at fair value is not designed. End the ''equity'' Ownership Period instead (a Business Disposal of an entity held at ''equity'' is refused; the exit at the end of that Ownership Period derecognises the stake), or keep it at ''equity'''),
            c.is_refusal = 1 and c.field = 'retained_interest_method', concat('retained_interest_method ', c.value, ' does not fit the stake kept: a retained interest above 0 needs the method ''equity'' or ''none'' (IFRS 9), and a disposal that keeps nothing declares no method (konsolidat#310 K2.5)'),
            c.is_refusal = 1, concat('share_disposed_pct plus retained_interest_pct must equal the holding at the disposal date: ', c.value, ' (konsolidat#310 K2.5)'),
            c.value = '', 'missing',
            c.is_account = 1 and coalesce(ch.main_account_id, '') = '', 'not a posting account of the chart',
            ''
        ) as reason
    from checks as c
    left join chart as ch
        on ch.main_account_id = c.value
)

select
    deal as business_disposal,
    consolidation_group,
    disposed_entity,
    disposal_date,
    field,
    declared_value,
    reason
from judged
where reason != ''
order by business_disposal, field
