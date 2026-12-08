{{ config(severity='warn') }}

{# konsol#660 B2, task T6. HMD: konsol#660 comment 7500860723, Q1 (a): an associate's budgeted profit is the net P&L
   of its OWN budget rows, and an associate with no rows posts nothing. This is a standing-rule choice of 8 Dec 2026,
   NOT the product owner's pick; another answer to Q1 changes this test.

   gold_budget_equity_method posts nothing for an associate whose own rows have no net P&L, and nothing fails. This
   test names it. One row per (consolidation_group, cycle, associate) where the associate is one of
     (i)   budget_equity: held at 'equity' with a complete chain in gold_budget_entity_ownership (the budget ownership
           gold_budget_equity_method itself reads) in any period of the Cycle's fiscal year;
     (ii)  actuals_equity: held at 'equity' with a complete chain in gold_entity_ownership (the actuals ownership) at
           the as-of period of the Cycle, and with NO row of any method in gold_budget_entity_ownership in the Cycle's
           year. The budget ownership's spine is the budget's own rows (budget_consolidation_inputs()), so an associate
           with no budget row in any Cycle of the year is not there at all; the actuals are then the only place that
           names it. Where the budget ownership has rows, it governs;
     (iii) b1_equity_stake: the disposed entity of a Business Disposal with retained_interest_method 'equity' whose
           disposal_date falls in a Regular period of the Cycle's fiscal year (konsol#660 B1: the stake kept). Kept
           because (i) covers such a stake only when the entity has budget rows after the disposal;
   and gold_budget_equity_method has no row for (group, Cycle, associate).

   Why the pick-up and not the budget rows (konsol#660 B2 review, finding 2a): the pick-up reads only P&L accounts
   (budget_equity_pnl(), macros/budget_rates.sql: silver_main_accounts.is_pnl = 1, net non-zero) and posts only a
   share above 0.01; an associate with balance-sheet rows only, or P&L netting to zero, has budget rows and no
   pick-up. Reading the model's own output names exactly the associates it posts nothing for, with no second copy of
   its rule. basis lists which of (i)-(iii) held; reason is the fixed text below.

   As-of period for (ii) (decided here, a judgement): the Regular period in epm_staging.fiscal_periods that contains
   the Cycle's as_of_date. When as_of_date is the 1900-01-01 default, or no declared Regular period contains it (a plan
   for FY2026 with as_of_date at the end of FY2025 is normal when the calendar starts in FY2026), the Cycle year's first
   Regular period. Approved Cycles: epm_staging.budget_cycles holds approved (docstatus 1) Cycles only.

   Fixtures: test_fixtures/assert_budget_associate_has_rows.must_flag.sql (flags 1, associate=ZZAS2: no rows at all,
   named by the actuals), .bs_only.must_flag.sql (associate=ZZBS: balance-sheet rows only),
   .budget_ownership_only.must_flag.sql (associate=ZZBO: an associate only the budget ownership sees, P&L netting to
   0), .b1_stake.must_flag.sql (basis=b1_equity_stake), .below_posting_floor.must_flag.sql (associate=ZZFL: a
   25% share of -0.03, at or below the 0.01 posting floor) and .clean.sql.
   IN with a tuple, never a LEFT JOIN null test (join_use_nulls=0); no correlated subquery (ClickHouse 24.8). #}
with cycles as (
    select
        name as cycle,
        any(scenario_id) as scenario_id,
        any(toUInt16(fiscal_year)) as fiscal_year,
        any(as_of_date) as as_of_date
    from {{ source('epm_staging', 'budget_cycles') }}
    group by name
),

{# pick 0: the Regular period holding as_of_date; pick 1: the Cycle year's Regular periods (the fallback) #}
asof_candidates as (
    select
        c.cycle as cycle,
        0 as pick,
        toUInt16(fp.fiscal_year) as p_year,
        toUInt16(fp.fiscal_period) as p_period
    from cycles as c
    cross join {{ source('epm_staging', 'fiscal_periods') }} as fp
    where c.as_of_date != toDate32('1900-01-01')
      and fp.period_type = 'Regular'
      and fp.start_date <= c.as_of_date
      and fp.end_date >= c.as_of_date

    union all

    select
        c.cycle as cycle,
        1 as pick,
        toUInt16(fp.fiscal_year) as p_year,
        toUInt16(fp.fiscal_period) as p_period
    from cycles as c
    cross join {{ source('epm_staging', 'fiscal_periods') }} as fp
    where fp.period_type = 'Regular'
      and toUInt16(fp.fiscal_year) = c.fiscal_year
),

asof as (
    select
        cycle,
        argMin(p_year, (pick, p_year, p_period)) as asof_year,
        argMin(p_period, (pick, p_year, p_period)) as asof_period
    from asof_candidates
    group by cycle
),

{# (i) the budget ownership, any period of the Cycle's year #}
budget_equity as (
    select distinct
        c.cycle as cycle,
        bo.consolidation_group as consolidation_group,
        bo.data_area_id as associate,
        'budget_equity' as basis
    from cycles as c
    inner join (
        select consolidation_group, data_area_id, toUInt16(fiscal_year) as bo_year
        from {{ ref('gold_budget_entity_ownership') }}
        where consolidation_method = 'equity'
          and has_complete_chain = 1
    ) as bo
        on bo.bo_year = c.fiscal_year
),

{# (ii) the actuals ownership at the as-of period, for an entity the budget ownership has no row for that year #}
actuals_equity as (
    select
        a.cycle as cycle,
        eo.consolidation_group as consolidation_group,
        eo.data_area_id as associate,
        'actuals_equity' as basis
    from asof as a
    inner join (
        select consolidation_group, data_area_id, toUInt16(fiscal_year) as fiscal_year, toUInt16(fiscal_period) as fiscal_period
        from {{ ref('gold_entity_ownership') }}
        where consolidation_method = 'equity'
          and has_complete_chain = 1
    ) as eo
        on eo.fiscal_year = a.asof_year
        and eo.fiscal_period = a.asof_period
    inner join cycles as c on c.cycle = a.cycle
    where (eo.consolidation_group, eo.data_area_id, c.fiscal_year) not in (
        select consolidation_group, data_area_id, toUInt16(fiscal_year)
        from {{ ref('gold_budget_entity_ownership') }}
    )
),

{# the Regular period holding each disposal's date, so the deal's fiscal year is the declared one #}
deal_years as (
    select
        d.name as deal,
        any(toUInt16(fp.fiscal_year)) as deal_year
    from {{ source('epm_staging', 'business_disposals') }} as d
    cross join {{ source('epm_staging', 'fiscal_periods') }} as fp
    where {{ deal_period_holds('fp', 'd.disposal_date') }}
    group by d.name
),

b1_equity_stake as (
    select
        c.cycle as cycle,
        bd.consolidation_group as consolidation_group,
        bd.disposed_entity as associate,
        'b1_equity_stake' as basis
    from (
        select name, consolidation_group, disposed_entity
        from {{ source('epm_staging', 'business_disposals') }}
        where retained_interest_method = 'equity'
          and toFloat64(retained_interest_pct) > 0
    ) as bd
    inner join deal_years as dy on dy.deal = bd.name
    inner join cycles as c on c.fiscal_year = dy.deal_year
),

held as (
    select
        cycle,
        consolidation_group,
        associate,
        arrayStringConcat(arraySort(groupUniqArray(basis)), ', ') as basis
    from (
        select cycle, consolidation_group, associate, basis from budget_equity
        union all
        select cycle, consolidation_group, associate, basis from actuals_equity
        union all
        select cycle, consolidation_group, associate, basis from b1_equity_stake
    )
    group by cycle, consolidation_group, associate
),

{# the associates with a pick-up, by Cycle #}
picked_up as (
    select distinct cycle, consolidation_group, data_area_id
    from {{ ref('gold_budget_equity_method') }}
)

select
    h.consolidation_group as consolidation_group,
    c.scenario_id as scenario_id,
    h.cycle as cycle,
    c.fiscal_year as fiscal_year,
    h.associate as associate,
    h.basis as basis,
    'no equity pick-up: no net P&L in its own budget rows, or a share at or below the posting floor (konsol#660 B2)' as reason,
    concat(
        'group ', h.consolidation_group, ', associate ', h.associate, ', cycle ', h.cycle, ', FY', toString(c.fiscal_year),
        ' (', h.basis, '): no equity pick-up: no net P&L in its own budget rows, or a share at or below the posting floor (konsol#660 B2).'
    ) as message
from held as h
inner join cycles as c on c.cycle = h.cycle
where (h.cycle, h.consolidation_group, h.associate) not in (select cycle, consolidation_group, data_area_id from picked_up)
order by h.consolidation_group, h.cycle, h.associate
