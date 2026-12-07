-- PRD-12 test: every submitted disposal must have produced a gain or loss.
--
-- konsolidat#198 (row J6b): rewritten to read epm_staging.business_disposals instead of
-- ownership_periods, and gold_business_disposal_journal instead of gold_disposal_adjustments.
-- Why: since konsolidat#198 the disposal lives on the submitted Business Disposal document (submit =
-- approval), and gold_business_disposal_journal posts the balanced disposal journal from it;
-- gold_disposal_adjustments, which posted the one-sided 'disposal_gain_loss' row this test used to look
-- for, is gone. The Ownership Period only carries the effective share and the consolidation window, so
-- an Ownership Period flagged is_disposal is no longer a deal the warehouse must account for (on the
-- stack the deals are still Drafts: nothing submitted, nothing owed). Coupling this test to
-- ownership_periods would flag every disposal window for no reason.
--
-- Flags a submitted disposal whose journal has no `gain_loss` line. Two causes, both worth the
-- accountant's eye:
--   * a stake kept (retained_interest_pct > 0) that the journal cannot value: since konsolidat#310 K2.3 the
--     journal posts a disposal that keeps a stake, with the stake at fair value on line 106, but only when
--     the root declares retained_interest_account and retained_interest_currency has a Closing rate; else
--     it posts nothing rather than a journal without the stake (assert_disposal_accounts_declared and
--     assert_deal_rate_resolved name the cause). Fixture .must_flag: no retained_interest_account declared.
--     Before K2.3 every disposal that kept a stake was named here;
--   * no posting at all: the group has no root row in consolidation_groups, or the disposal date is
--     outside the declared calendar (row J7's guard names the missing declaration itself).
-- A disposal whose proceeds equal the carrying amount to the cent has no gain_loss line either and
-- is named here too; that coincidence is worth a look.
-- A second branch (konsolidat#310 K2.3 review finding 2) names a disposal the journal DID post that keeps a stake
-- (retained_interest_pct > 0) but has no line 106 'retained_interest': the stake left out of the gain. The journal is
-- built to post nothing instead (the retained account and the retained currency's rate are part of its `disposals`
-- filter), so no journal the model builds reaches this branch: it is the post-condition on that filter. The stake is
-- judged as the journal judges it before posting line 106 (review round 2, finding 4): fair value x the Closing rate
-- from retained_interest_currency into the group's reporting currency for the journal's period (1 in the group
-- currency), above materiality_floor(). A posted stake with no such rate is named too: the journal should not have
-- posted it.
-- Fixtures: .retained_currency_unrated.must_flag (the stake is in GBP, which has no rate; the journal posts nothing,
-- and the FIRST branch names it, cause no_gain_loss_line); .retained_line_missing.must_flag (the journal relation
-- seeded with every line but 106, cause no_retained_interest_line); .retained_fair_value_translated.must_flag (0.004
-- ZZX at 10 = 0.04 USD, material) and .retained_immaterial_after_rate (1 ZZX at 0.001 = 0.001 USD, passes).
-- Column cause: no_gain_loss_line or no_retained_interest_line (one token each, so a fixture can pin it with
-- `flag N cause=<value>`).
with posted as (
    select
        deal,
        countIf(account_role = 'gain_loss') as n_gain_loss,
        countIf(account_role = 'retained_interest') as n_retained,
        any(toUInt16(fiscal_year)) as fiscal_year,
        any(toUInt16(fiscal_period)) as fiscal_period
    from {{ ref('gold_business_disposal_journal') }}
    group by deal
),

group_currency as (
    select consolidation_group, any(reporting_currency) as reporting_currency
    from {{ source('epm_gold', 'consolidation_groups') }}
    where data_area_id = ''
    group by consolidation_group
),

{# the governed Closing rates the disposal journal translates at (actuals Rate Set only) #}
closing_rates as (
    select
        from_currency,
        to_currency,
        toUInt16(fiscal_year) as fiscal_year,
        toUInt16(fiscal_period) as fiscal_period,
        any(toFloat64(rate)) as closing_rate
    from {{ source('epm_staging', 'group_exchange_rates') }}
    where rate_type = 'Closing'
      and {{ actuals_rate_set_predicate() }}
    group by from_currency, to_currency, fiscal_year, fiscal_period
),

{# the stake kept, in the group's currency at the journal's period; a stake with no rate has no row #}
stake_in_group_currency as (
    select bd.name as deal, toFloat64(bd.retained_interest_fair_value) as fair_value
    from {{ source('epm_staging', 'business_disposals') }} as bd
    inner join group_currency as gc
        on gc.consolidation_group = bd.consolidation_group
    where bd.retained_interest_currency = gc.reporting_currency

    union all

    select bd.name as deal, toFloat64(bd.retained_interest_fair_value) * cr.closing_rate as fair_value
    from {{ source('epm_staging', 'business_disposals') }} as bd
    inner join group_currency as gc
        on gc.consolidation_group = bd.consolidation_group
    inner join posted as p
        on p.deal = bd.name
    inner join closing_rates as cr
        on cr.from_currency = bd.retained_interest_currency
        and cr.to_currency = gc.reporting_currency
        and cr.fiscal_year = p.fiscal_year
        and cr.fiscal_period = p.fiscal_period
    where bd.retained_interest_currency != gc.reporting_currency
)

select
    bd.name as business_disposal,
    bd.consolidation_group,
    bd.disposed_entity,
    bd.disposal_date,
    bd.retained_interest_pct,
    bd.total_proceeds,
    'no_gain_loss_line' as cause
from {{ source('epm_staging', 'business_disposals') }} as bd
left join (
    select deal, count() as n_lines
    from {{ ref('gold_business_disposal_journal') }}
    where account_role = 'gain_loss'
    group by deal
) as j
    on j.deal = bd.name
where coalesce(j.n_lines, 0) = 0

union all

select
    bd.name as business_disposal,
    bd.consolidation_group,
    bd.disposed_entity,
    bd.disposal_date,
    bd.retained_interest_pct,
    bd.total_proceeds,
    'no_retained_interest_line' as cause
from {{ source('epm_staging', 'business_disposals') }} as bd
inner join posted as j
    on j.deal = bd.name
where j.n_gain_loss > 0
  and j.n_retained = 0
  and toFloat64(bd.retained_interest_pct) > 0.0
  and (
        bd.name not in (select deal from stake_in_group_currency)
        or bd.name in (
            select deal from stake_in_group_currency where abs(fair_value) > {{ materiality_floor() }}
        )
      )
