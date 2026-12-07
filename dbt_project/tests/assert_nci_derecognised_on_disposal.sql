-- konsolidat#310 Q3 B, PR #424 review finding 2 (chosen under the 5 Nov 2026 standing rule, no silent fallback; NOT
-- Deepak Pai's own pick): after a full Business Disposal no non-controlling interest is left on the disposed entity.
-- IFRS 10.B98(a)(ii): on loss of control the parent derecognises the carrying amount of any NCI. Disposal line 104
-- derecognises the NCI the acquisition journal credited plus every gold_nci_attribution_journal NCI line
-- (carried_amounts()). An NCI posted anywhere else is not read, e.g. the opening NCI of a LEGACY partly owned
-- subsidiary (owned before the first trial balance, no Business Combination), which is a topside line in
-- gold_consolidation_adjustments. assert_disposal_accounts_declared refuses that disposal by name; this test is the
-- post-condition on the result, whatever the cause.
-- Flags a Business Disposal, a stake kept or not (konsolidat#310 K2.3: a disposal that keeps a stake derecognises the
-- whole subsidiary, NCI included, IFRS 10.B98(a)(ii); before K2.3 full disposals only), when
-- the disposed entity's cumulative balance on the group root's nci_account in gold_fully_consolidated_tb, summed
-- over every layer and every period up to AND including the disposal period (ord = fiscal_year x 1000 +
-- fiscal_period; macro disposal_window_starts()), is not 0 within materiality_floor(). Every layer counts: the entity
-- layer, the topside, the acquisition and disposal journals and the NCI attribution. A root that declares no
-- nci_account is assert_disposal_accounts_declared's.
-- Severity ERROR: NCI left on a sold entity is a wrong consolidated balance sheet.
-- Fixtures: .sql (fixture B of assert_disposal_hand_table, a Business Combination acquisition: -270 - 30 + 300 = 0,
-- passes), .legacy_topside.must_flag (opening NCI -240 on a topside line: flags 1) and
-- assert_disposal_hand_table.retained_partly_owned (fixture C, 40% sold and 30% kept: -270 - 30 + 300 = 0, passes;
-- with the journal of the base, which posted nothing for it, ZZ3400 kept -300 and the disposal was out of scope).
{{ config(severity='error') }}

with root as (
    select consolidation_group, any(nci_account) as nci_account
    from {{ source('epm_gold', 'consolidation_groups') }}
    where data_area_id = ''
    group by consolidation_group
),

submitted_disposals as (
    select name as deal, disposal_date
    from {{ source('epm_staging', 'business_disposals') }}
),

disposals as (
    select
        w.deal as deal,
        w.consolidation_group as consolidation_group,
        w.data_area_id as data_area_id,
        w.disposal_ord as disposal_ord,
        f.disposal_date as disposal_date,
        r.nci_account as nci_account
    from {{ disposal_window_starts() }} as w
    inner join submitted_disposals as f
        on f.deal = w.deal
    inner join root as r
        on r.consolidation_group = w.consolidation_group
    where r.nci_account != ''
),

nci_left as (
    select
        d.deal as deal,
        sum(toFloat64(t.amount)) as nci_balance
    from {{ ref('gold_fully_consolidated_tb') }} as t
    inner join disposals as d
        on d.consolidation_group = t.consolidation_group
        and d.data_area_id = t.data_area_id
        and d.nci_account = t.main_account
    where toUInt32(t.fiscal_year) * 1000 + toUInt32(t.fiscal_period) <= d.disposal_ord
    group by d.deal
)

select
    d.deal as business_disposal,
    d.consolidation_group as consolidation_group,
    d.data_area_id as disposed_entity,
    d.disposal_date as disposal_date,
    d.nci_account as nci_account,
    n.nci_balance as nci_left_after_disposal
from nci_left as n
inner join disposals as d
    on d.deal = n.deal
where abs(n.nci_balance) > {{ materiality_floor() }}
order by business_disposal
