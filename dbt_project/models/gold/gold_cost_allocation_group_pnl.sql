{{
    config(
        engine='MergeTree()',
        order_by='(consolidation_group, scenario_id, data_area_id, fiscal_year, fiscal_period, allocation_dimension, member, main_account)'
    )
}}

-- The allocated P&L by department at group level (konsol#269 option E, final
-- stage; option A, chosen under the standing rule on 5 Dec 2026: an overlay
-- beside the consolidated P&L, the statutory consolidation untouched). One row
-- per (consolidation group, scenario, entity, year, period, allocation
-- dimension, member, account): the entity's allocated P&L
-- (gold_cost_allocation_pnl: booked, allocated, after, in entity currency)
-- translated into the group's currency at the rate, and carried at the share,
-- that gold_consolidated_trial_balance (the CTB) already applies to that entity
-- and period. The Group Allocated Profit and Loss report and the Excel Dataset
-- allocated_group_pnl read it.
--
-- Rate, method and share are READ BACK from the CTB, never recomputed:
--   * the CTB carries on every row translation_rate (chosen per account by the
--     chart's fx_method: average, the as-of historical tranche, else closing;
--     1.0 for a same-currency entity), closing_rate, average_rate, ownership_pct,
--     consolidation_method and reporting_currency (macros/consolidation_core.sql,
--     `rated`), and group_amount = translated x (ownership_pct if proportional
--     else 1.0) (`consolidated`; konsolidat#204 (a), konsol#117 pairs 2 and 3).
--   * Per (group, entity, year, period): any() of those facts, which the core
--     sets once per entity spine row (entity_spine), so any() is the one value.
--   * Per (group, entity, year, period, account): any(translation_rate) of the
--     CTB rows of that account -> rate_source 'account'. An account the CTB does
--     not hold for the entity and period (a Declared Allocation Account that no
--     trial balance row ever touched) takes the entity-period's Average or
--     Closing rate by the account's declared fx_method, the core's own rule
--     applied to the core's own rates -> rate_source 'entity_period'. An account
--     declared historical with no CTB row has no tranche to read and is left
--     out; assert_cost_allocation_group_pnl_entity_resolved names it.
--   * group_share = 1.0 for 'full', ownership_pct for 'proportional': the CTB's
--     factor. 'equity', 'none', an unresolved chain and a period outside the
--     ownership window have no CTB row, so the entity has no row here either;
--     assert_cost_allocation_group_pnl_excluded_named lists them, and an entity
--     the ownership consolidates but the CTB lacks is an error, named by
--     assert_cost_allocation_group_pnl_entity_resolved.
--
-- Deal periods (konsol#757 review M1). Under 'Pro-rate by days' the group's
-- P&L of a mid-period acquisition or disposal is cut to the days the group held
-- the entity DOWNSTREAM of the CTB: gold_acquisition_adjustments (pnl_proration)
-- and gold_business_disposal_journal (line 105, post_disposal_pnl) post
-- -group_amount x partial_period_removed_fraction() per P&L account, and
-- gold_fully_consolidated_tb carries CTB + journals. The CTB itself holds the
-- whole period, so a view that only re-read the CTB carried the days the group
-- did not own. period_fraction is read from those journals: the deal date and
-- the period they placed the deal in (so the view pro-rates exactly when, and
-- for the deal, the consolidation does: the treatment, the deal document and
-- deal_period_holds() are decided there once), and the one macro both journals
-- call gives the removed fraction over the period's declared span
-- (declared_periods()). The fraction is one per (group, entity, period) and
-- applies to every account of the entity, the Declared Allocation Account the
-- CTB never holds included, so the allocation legs still net to zero; the
-- journals' per-account lines could not give that (an account without a trial
-- balance row has no line, and a line under materiality_floor() is dropped).
-- Outside a deal period no journal line exists and period_fraction is 1.0.
--
-- The year-end close (konsol#757 review M2; konsolidat#259-1, decided by
-- Deepak Pai, 6 Oct 2026: the year-end close moves amounts already translated
-- and creates no exchange difference). On a P&L key's close row the core sets
--   translated = (local + the year's local so far) x rate - the year's
--                translated so far
-- (consolidation_core.sql, close_pnl: the adjustment rides in
-- retranslation_amount), so the key's translated year returns to zero. The view
-- applies the same formula to its own rows: on a close row of a P&L account
-- close_adjustment = the year's booked_local so far x translation_rate - the
-- year's booked_local x rate so far, over the same (group, scenario, entity,
-- dimension, member, account) in earlier periods of the fiscal year. Summed
-- over the members of an account it equals the CTB's adjustment for the
-- account, so booked ties on the close row too
-- (assert_cost_allocation_group_pnl_booked_ties_to_ctb, no period excluded)
-- and each member's booked P&L nets to 0 through the close, except in a year
-- with a pro-rated deal period or a proportional share change, as in the core
-- (assert_cost_allocation_group_pnl_year_end_close_nets_to_zero, fixture-only
-- for that reason). Booked only: no run posts in a Closing period, an
-- allocation line is never reversed by the close, so allocated translates at
-- the row's rate and keeps the year's reallocation on each member. The window
-- reads the view's own prior rows: gold_cost_allocation_pnl holds every period
-- the scenario trial balance holds for a year a run allocates in, so the year
-- is complete.
--
-- Which row is a close row (konsol#757 review round 2, MAJOR 1): the one the
-- core closes, and only that. The mark is gold_trial_balance_by_partner.
-- is_year_end_close (posting_layer 'Year-end close' in silver_gl_entries),
-- read at the (entity, year, period, account) grain, which is what the CTB's
-- source carries into close_pnl (`is_year_end_close = 1 and is_pnl = 1`).
-- silver_tb_movements sets it only on the close it synthesizes: a Period-end
-- balance year that a later year follows, a Closing period the entity did not
-- claim with an upload, one retained-earnings account (years_to_close). A
-- Closing period the entity claimed itself (tb_accepts_closing), or a
-- Movement-basis entity's own close, carries no mark and the CTB translates it
-- as activity; so does the view, and booked still ties. Keying on
-- fiscal_periods.period_type = 'Closing' instead, as the view first did,
-- adjusted those rows too and broke the tie wherever rates moved in the year
-- (fixture claimed_closing_period). The CTB's own output does not carry the
-- mark (its final select drops is_year_end_close), so the view reads the same
-- upstream table the core does; a key's close rows are never mixed with
-- activity in one period, so max() over partners and dimensions is exact.
--
-- Groups: one row set per consolidation_group the CTB consolidates the entity
-- into (the core's per-ancestor fan-out), so an entity in two hierarchies is in
-- both groups' views, each in that group's currency at that group's share.
-- Scenario: the actual scenario (epm_gold.scenario_definitions, type actual and
-- active; the id the scenario trial balance stamps on the actuals). The CTB is
-- the actuals' consolidation; a budget or forecast allocation is listed by the
-- excluded_named test and is a follow-up stage over the consolidated budget.
--
-- Dimension columns: the stage C shape. A K.EPM read binds a dimension argument
-- to a column named after the dimension, so besides `member` and
-- `allocation_dimension` the table carries one column per budget dimension
-- (get_budget_dimensions(), the set the lines were computed on): the row's own
-- dimension carries the member ('' = Unassigned stays '', konsol#111), every
-- other is NULL, and no dimension is named here
-- (assert_cost_allocation_group_pnl_member_on_own_dimension pins it). With zero
-- budget dimensions the loop emits nothing and the table still builds.
--
-- Amounts: booked_local / allocated_local / after_local are the entity's,
-- Decimal(38,16), copied. booked_amount / allocated_amount / after_amount are
-- the group's, Float64 as the CTB's translated amounts are, and named after
-- konsol's Measures (a K.EPM read builds sum(<measure name>)):
--   booked_amount    = (booked_local x translation_rate + close_adjustment)
--                      x group_share x period_fraction
--   allocated_amount = allocated_local x translation_rate x group_share x period_fraction
--   after_amount     = booked_amount + allocated_amount
-- Per entity and period the allocation lines net to zero in entity currency
-- (assert_cost_allocation_pnl_conserved); translated at one rate per account,
-- one share and one fraction, they net to zero here too when the touched
-- accounts share a rate, so the group total is unchanged
-- (assert_cost_allocation_group_pnl_conserved, within materiality_floor()), and
-- booked ties to the group's figure for the account, the CTB's group_amount
-- plus the journals' pro-rating lines, account by account
-- (assert_cost_allocation_group_pnl_booked_ties_to_ctb).
--
-- join_use_nulls=0: the LEFT JOINs below carry presence flags or read a default
-- that is the right value (has_account_rate; the chart's fx_method reads '' on
-- a miss, which is the closing rate, as the core treats an undeclared account;
-- a deal-fraction miss reads removed 0, so period_fraction is 1.0; a chart miss
-- reads is_pnl 0, so no close adjustment). The close mark is read with IN, not
-- a LEFT JOIN: a LEFT JOIN on a subquery whose flag is a constant gave every
-- unmatched row the constant, 1, in CI's ClickHouse (run 47612077143: P2
-- carried a close adjustment), and an IN has no default to read. The
-- entity-period facts are an INNER
-- JOIN on purpose: an entity the CTB does not consolidate gets no row, and the
-- two tests above say which and why.
-- Fixtures: dbt_project/test_fixtures/assert_cost_allocation_group_pnl_*.sql.

{%- set dims = get_budget_dimensions() %}

with actual_scenarios as (
    select scenario_id
    from {{ source('epm_gold', 'scenario_definitions') }}
    where scenario_type = 'actual' and is_active = 1
),

pnl as (
    select
        p.scenario_id as scenario_id,
        p.data_area_id as data_area_id,
        p.fiscal_year as fiscal_year,
        p.fiscal_period as fiscal_period,
        p.allocation_dimension as allocation_dimension,
        p.member as member,
        p.main_account as main_account,
        p.currency as currency,
        p.booked as booked,
        p.allocated as allocated,
        p.after as after,
        p.runs as runs
    from {{ ref('gold_cost_allocation_pnl') }} as p
    where p.scenario_id in (select scenario_id from actual_scenarios)
),

allocated_periods as (
    select distinct data_area_id, fiscal_year, fiscal_period
    from pnl
),

-- the CTB rows of the allocated entities and periods, keyed as the allocated
-- P&L keys its periods (UInt16 year, UInt8 period)
ctb as (
    select
        c.consolidation_group as consolidation_group,
        c.data_area_id as data_area_id,
        toUInt16(c.fiscal_year) as fiscal_year,
        toUInt8(c.fiscal_period) as fiscal_period,
        c.main_account as main_account,
        c.reporting_currency as reporting_currency,
        c.ownership_pct as ownership_pct,
        c.consolidation_method as consolidation_method,
        c.closing_rate as closing_rate,
        c.average_rate as average_rate,
        c.translation_rate as translation_rate
    from {{ ref('gold_consolidated_trial_balance') }} as c
    where (c.data_area_id, toUInt16(c.fiscal_year), toUInt8(c.fiscal_period))
          in (select data_area_id, fiscal_year, fiscal_period from allocated_periods)
),

-- the facts the core sets once per (group, entity, period)
ctb_entity_period as (
    select
        consolidation_group,
        data_area_id,
        fiscal_year,
        fiscal_period,
        any(reporting_currency) as group_currency,
        any(ownership_pct) as ownership_pct,
        any(consolidation_method) as consolidation_method,
        any(closing_rate) as closing_rate,
        any(average_rate) as average_rate
    from ctb
    group by consolidation_group, data_area_id, fiscal_year, fiscal_period
),

-- the rate the core applied to each account it holds
ctb_account_rate as (
    select
        consolidation_group,
        data_area_id,
        fiscal_year,
        fiscal_period,
        main_account,
        toFloat64(any(assumeNotNull(translation_rate))) as account_rate,
        toUInt8(1) as has_account_rate
    from ctb
    where translation_rate is not null
    group by consolidation_group, data_area_id, fiscal_year, fiscal_period, main_account
),

chart as (
    select main_account_id, fx_method, is_pnl
    from {{ ref('silver_main_accounts') }}
),

-- the declared span of every calendar period (UInt16 keys)
declared as (
    select dp.fiscal_year as fiscal_year, dp.fiscal_period as fiscal_period, dp.start_date as start_date, dp.end_date as end_date
    from {{ declared_periods() }} as dp
),

-- the deal periods the consolidation pro-rated, read back from the journals'
-- lines: the deal date they carry and the period they posted it in
acquisition_deals as (
    select
        consolidation_group,
        data_area_id,
        toUInt16(fiscal_year) as deal_year,
        toUInt16(fiscal_period) as deal_period,
        any(acquisition_date) as deal_date
    from {{ ref('gold_acquisition_adjustments') }}
    where adjustment_type = 'pnl_proration'
    group by consolidation_group, data_area_id, deal_year, deal_period
),

disposal_deals as (
    select
        consolidation_group,
        data_area_id,
        toUInt16(fiscal_year) as deal_year,
        toUInt16(fiscal_period) as deal_period,
        any(disposal_date) as deal_date
    from {{ ref('gold_business_disposal_journal') }}
    where account_role = 'post_disposal_pnl'
    group by consolidation_group, data_area_id, deal_year, deal_period
),

-- the share of the deal period the group did NOT hold the entity, by the one
-- macro the journals call, over the period's declared span; summed when an
-- entity was bought and sold in one period
deal_fractions as (
    select
        consolidation_group,
        data_area_id,
        deal_year as fiscal_year,
        toUInt8(deal_period) as fiscal_period,
        sum(removed) as removed_fraction
    from (
        select
            a.consolidation_group as consolidation_group,
            a.data_area_id as data_area_id,
            a.deal_year as deal_year,
            a.deal_period as deal_period,
            {{ partial_period_removed_fraction('acquisition', 'a.deal_date', 'd.start_date', 'd.end_date') }} as removed
        from acquisition_deals as a
        inner join declared as d
            on d.fiscal_year = a.deal_year
            and d.fiscal_period = a.deal_period

        union all

        select
            s.consolidation_group as consolidation_group,
            s.data_area_id as data_area_id,
            s.deal_year as deal_year,
            s.deal_period as deal_period,
            {{ partial_period_removed_fraction('disposal', 's.deal_date', 'd.start_date', 'd.end_date') }} as removed
        from disposal_deals as s
        inner join declared as d
            on d.fiscal_year = s.deal_year
            and d.fiscal_period = s.deal_period
    )
    group by consolidation_group, data_area_id, deal_year, deal_period
),

-- the core's close mark, at the grain the view keys its rows on: the
-- (entity, year, period, account)s whose trial balance rows silver synthesized
-- as the year-end close (konsolidat#259; see the header)
close_marks as (
    select
        data_area_id,
        toUInt16(fiscal_year) as fiscal_year,
        toUInt8(fiscal_period) as fiscal_period,
        main_account
    from {{ ref('gold_trial_balance_by_partner') }}
    where is_year_end_close = 1
    group by data_area_id, fiscal_year, fiscal_period, main_account
),

-- every allocated row, once per group that consolidates its entity in its period
fanned as (
    select
        g.consolidation_group as consolidation_group,
        p.scenario_id as scenario_id,
        p.data_area_id as data_area_id,
        p.fiscal_year as fiscal_year,
        p.fiscal_period as fiscal_period,
        p.allocation_dimension as allocation_dimension,
        p.member as member,
        p.main_account as main_account,
        p.currency as currency,
        g.group_currency as group_currency,
        g.consolidation_method as consolidation_method,
        g.ownership_pct as ownership_pct,
        if(g.consolidation_method = 'proportional', g.ownership_pct, 1.0) as group_share,
        g.closing_rate as closing_rate,
        g.average_rate as average_rate,
        p.booked as booked,
        p.allocated as allocated,
        p.after as after,
        p.runs as runs
    from pnl as p
    inner join ctb_entity_period as g
        on g.data_area_id = p.data_area_id
        and g.fiscal_year = p.fiscal_year
        and g.fiscal_period = p.fiscal_period
),

rated as (
    select
        f.consolidation_group as consolidation_group,
        f.scenario_id as scenario_id,
        f.data_area_id as data_area_id,
        f.fiscal_year as fiscal_year,
        f.fiscal_period as fiscal_period,
        f.allocation_dimension as allocation_dimension,
        f.member as member,
        f.main_account as main_account,
        f.currency as currency,
        f.group_currency as group_currency,
        f.consolidation_method as consolidation_method,
        f.ownership_pct as ownership_pct,
        f.group_share as group_share,
        toFloat64(1.0) - df.removed_fraction as period_fraction,
        f.booked as booked,
        f.allocated as allocated,
        f.after as after,
        f.runs as runs,
        multiIf(
            ar.has_account_rate = 1, ar.account_rate,
            ma.fx_method = 'historical', toFloat64(0),
            ma.fx_method = 'average', f.average_rate,
            f.closing_rate) as translation_rate,
        multiIf(
            ar.has_account_rate = 1, 'account',
            ma.fx_method = 'historical', 'unresolved',
            'entity_period') as rate_source,
        toUInt8(ma.is_pnl = 1
                and (f.data_area_id, f.fiscal_year, f.fiscal_period, f.main_account)
                    in (select data_area_id, fiscal_year, fiscal_period, main_account from close_marks)) as is_pnl_close_row
    from fanned as f
    left join ctb_account_rate as ar
        on ar.consolidation_group = f.consolidation_group
        and ar.data_area_id = f.data_area_id
        and ar.fiscal_year = f.fiscal_year
        and ar.fiscal_period = f.fiscal_period
        and ar.main_account = f.main_account
    left join chart as ma
        on ma.main_account_id = f.main_account
    left join deal_fractions as df
        on df.consolidation_group = f.consolidation_group
        and df.data_area_id = f.data_area_id
        and df.fiscal_year = f.fiscal_year
        and df.fiscal_period = f.fiscal_period
),

-- the year-end close, as the core closes a P&L key (konsolidat#259-1): on a
-- row the core marked as the close, the booked year so far is re-expressed at
-- the close row's rate, so the key's translated year nets to zero
closed as (
    select
        *,
        if(
            is_pnl_close_row = 1,
            ifNull(sum(toFloat64(booked)) over key_year_before, toFloat64(0)) * translation_rate
                - ifNull(sum(toFloat64(booked) * translation_rate) over key_year_before, toFloat64(0)),
            toFloat64(0)
        ) as close_adjustment
    from rated
    window
        key_year_before as (
            partition by consolidation_group, scenario_id, data_area_id, fiscal_year, allocation_dimension, member, main_account
            order by fiscal_period
            rows between unbounded preceding and 1 preceding
        )
)

select
    consolidation_group,
    scenario_id,
    data_area_id,
    fiscal_year,
    fiscal_period,
    allocation_dimension,
    member,
    main_account,
    {%- for d in dims %}
    if(allocation_dimension = '{{ d.name }}', member, NULL) as {{ d.name }},
    {%- endfor %}
    currency,
    group_currency,
    consolidation_method,
    ownership_pct,
    group_share,
    period_fraction,
    translation_rate,
    rate_source,
    close_adjustment,
    booked as booked_local,
    allocated as allocated_local,
    after as after_local,
    (toFloat64(booked) * translation_rate + close_adjustment) * group_share * period_fraction as booked_amount,
    toFloat64(allocated) * translation_rate * group_share * period_fraction as allocated_amount,
    (toFloat64(booked) * translation_rate + close_adjustment) * group_share * period_fraction
        + toFloat64(allocated) * translation_rate * group_share * period_fraction as after_amount,
    runs
from closed
-- a historical-rate account with no CTB row: named by
-- assert_cost_allocation_group_pnl_entity_resolved, never translated at 0
where rate_source != 'unresolved'
