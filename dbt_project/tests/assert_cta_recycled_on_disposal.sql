-- PRD-12 test: CTA must be recycled to P&L on disposal (IAS 21.48).
--
-- konsolidat#198 (row J6b): rewritten to read epm_staging.business_disposals instead of
-- ownership_periods, and gold_business_disposal_journal instead of gold_disposal_adjustments.
-- Why: since konsolidat#198 the disposal lives on the submitted Business Disposal document (submit =
-- approval), and gold_business_disposal_journal recycles the disposed entity's accumulated CTA as its
-- `cta` line (account_role 'cta', main_account 'CTA'); gold_disposal_adjustments, which posted the
-- one-sided 'cta_recycling' row this test used to look for, is gone. The Ownership Period only carries
-- the effective share and the consolidation window, so an is_disposal Ownership Period is no longer a
-- deal the warehouse must account for (on the stack the deals are still Drafts: nothing submitted).
--
-- Flags a submitted disposal of an entity whose accumulated CTA in the group, from gold_fx_revaluation
-- up to and including the disposal period, is not zero, when the disposal journal has no `cta` line.
-- The disposal period is the calendar period (epm_staging.fiscal_periods, start_date <= date <=
-- end_date, Regular periods only) holding the disposal date, exactly as the journal maps it, and
-- the CTA is summed by (fiscal_year, fiscal_period) tuple, never by date or month. A disposal with a
-- retained interest posts no journal at all, so a non-zero CTA names it here as well as in
-- assert_disposal_gain_loss_exists. A disposal date outside the declared calendar has no period and
-- is not checked here (row J7's guard names it). A same-currency entity's CTA is 0 and is never owed.
--
-- konsolidat#310 Q3 B (decided 22 Nov 2026 by Deepak Pai), task K1.4: the AMOUNT is checked too, and it is the
-- group's share (IAS 21.48B). gold_fx_revaluation holds the CTA at 100% of the entity; the NCI's part of it is
-- the CTA leg of gold_nci_attribution_journal (account_role 'cta', which credits CTA back to the group). What
-- the group carries is the sum of both, as carried_amounts() reads it, and the disposal journal's cta lines
-- post its negative:
--     sum(journal cta lines) = -(accumulated CTA layer + accumulated NCI attribution CTA leg)
-- through the disposal period, by tuple. Fixture B: CTA -50 of which 15 is the attribution leg; recycled +35
-- (the old rule expected +50, the whole CTA, and a 70% subsidiary would have recycled the NCI's share too).
-- A disposal whose journal has no cta line recycles 0, so a non-zero group share names it here too.
-- Fixtures: .group_share (passes, +35) and .whole_cta.must_flag (a journal that recycled the whole +50).
--
-- PR #424 review finding 1: the CTA is summed from the journal's own lower bound, the macro
-- disposal_window_starts() (the period after the previous Business Disposal of the entity in the group, or the period
-- after its latest exit period): what an earlier disposal or exit recycled is not owed again. A disposal after a
-- re-entry owes the CTA of the current holding only. Fixtures assert_disposal_hand_table.reentry_after_disposal and
-- .reentry_after_exit expect this test to pass (CTA +40 each, not +80).
with disposal_period as (
    select
        bd.name as deal,
        argMin(toUInt16(fp.fiscal_year), (toUInt16(fp.fiscal_year), toUInt16(fp.fiscal_period))) as fiscal_year,
        argMin(toUInt16(fp.fiscal_period), (toUInt16(fp.fiscal_year), toUInt16(fp.fiscal_period))) as fiscal_period
    from {{ source('epm_staging', 'business_disposals') }} as bd
    cross join {{ source('epm_staging', 'fiscal_periods') }} as fp
    where {{ deal_period_holds('fp', 'bd.disposal_date') }}
    group by bd.name
),

disposals as (
    select
        bd.name as deal,
        bd.consolidation_group as consolidation_group,
        bd.disposed_entity as data_area_id,
        bd.disposal_date as disposal_date,
        dp.fiscal_year as fiscal_year,
        dp.fiscal_period as fiscal_period,
        w.from_ord as from_ord
    from {{ source('epm_staging', 'business_disposals') }} as bd
    inner join disposal_period as dp
        on dp.deal = bd.name
    inner join {{ disposal_window_starts() }} as w
        on w.deal = bd.name
),

accumulated_cta as (
    select
        d.deal as deal,
        sum(fx.cta_amount) as accumulated_cta
    from {{ ref('gold_fx_revaluation') }} as fx
    inner join disposals as d
        on d.consolidation_group = fx.consolidation_group
        and d.data_area_id = fx.data_area_id
    where (toUInt16(fx.fiscal_year), toUInt16(fx.fiscal_period)) <= (d.fiscal_year, d.fiscal_period)
      and toUInt32(fx.fiscal_year) * 1000 + toUInt32(fx.fiscal_period) >= d.from_ord
    group by d.deal
),

attribution_cta as (
    select
        d.deal as deal,
        sum(n.amount) as attribution_cta
    from {{ ref('gold_nci_attribution_journal') }} as n
    inner join disposals as d
        on d.consolidation_group = n.consolidation_group
        and d.data_area_id = n.data_area_id
    where n.account_role = 'cta'
      and (toUInt16(n.fiscal_year), toUInt16(n.fiscal_period)) <= (d.fiscal_year, d.fiscal_period)
      and toUInt32(n.fiscal_year) * 1000 + toUInt32(n.fiscal_period) >= d.from_ord
    group by d.deal
),

cta_lines as (
    select deal, sum(adjustment_amount) as recycled_cta
    from {{ ref('gold_business_disposal_journal') }}
    where account_role = 'cta'
    group by deal
),

-- one row per deal that has a CTA layer; a deal with none is not owed a recycling
expected as (
    select
        d.deal as deal,
        c.accumulated_cta as accumulated_cta,
        coalesce(a.attribution_cta, 0.0) as attribution_cta,
        -(c.accumulated_cta + coalesce(a.attribution_cta, 0.0)) as expected_recycled
    from disposals as d
    inner join accumulated_cta as c
        on c.deal = d.deal
    left join attribution_cta as a
        on a.deal = d.deal
)

select
    d.deal as business_disposal,
    d.consolidation_group,
    d.data_area_id as disposed_entity,
    d.disposal_date,
    e.accumulated_cta,
    e.attribution_cta,
    e.expected_recycled,
    coalesce(l.recycled_cta, 0.0) as recycled_cta
from disposals as d
inner join expected as e
    on e.deal = d.deal
left join cta_lines as l
    on l.deal = d.deal
where abs(coalesce(l.recycled_cta, 0.0) - e.expected_recycled) > {{ materiality_floor() }}
