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
-- (retained_interest_pct > 0, retained_interest_fair_value above materiality_floor()) but has no line 106
-- 'retained_interest': the stake left out of the gain. The journal is built to post nothing instead (the retained
-- account and the retained currency's rate are part of its `disposals` filter), so this branch is the post-condition
-- on that filter. Fixture .retained_currency_unrated.must_flag: the stake is in GBP, which has no rate; the journal
-- posts nothing and the first branch names it. With the rate clause deleted from the model the journal posts every
-- line but 106, and the second branch names it (proved by hand on the K2.3 review fix).
-- Column cause: 'no gain_loss line' or 'no retained_interest line'.
select
    bd.name as business_disposal,
    bd.consolidation_group,
    bd.disposed_entity,
    bd.disposal_date,
    bd.retained_interest_pct,
    bd.total_proceeds,
    'no gain_loss line' as cause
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
    'no retained_interest line' as cause
from {{ source('epm_staging', 'business_disposals') }} as bd
inner join (
    select
        deal,
        countIf(account_role = 'gain_loss') as n_gain_loss,
        countIf(account_role = 'retained_interest') as n_retained
    from {{ ref('gold_business_disposal_journal') }}
    group by deal
) as j
    on j.deal = bd.name
where j.n_gain_loss > 0
  and j.n_retained = 0
  and toFloat64(bd.retained_interest_pct) > 0.0
  and abs(toFloat64(bd.retained_interest_fair_value)) > {{ materiality_floor() }}
