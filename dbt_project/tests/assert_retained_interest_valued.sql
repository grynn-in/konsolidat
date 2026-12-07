{{ config(severity='warn') }}
-- konsolidat#310 K2.5 (standing rule of 5 Dec 2026, NOT Deepak Pai's own pick): a submitted Business Disposal that keeps a
-- stake (retained_interest_pct > 0) with a retained_interest_fair_value of 0. The stake enters at its fair value at the date
-- control is lost (IFRS 10.B98(b)(iii); IFRS 10.25 / IAS 28.22 / IFRS 9.5.1.1): at 0 the gain or loss on the disposal is
-- understated by the whole stake, and an equity-method stake starts from nothing. It is a warning, not a refusal: a stake
-- that is truly worthless is a valid, if rare, declaration; the group accepts the figure knowingly or declares the value.
-- Two reasons, one per method: 'none' (the stake is an IFRS 9 financial asset) and 'equity' (an associate or joint venture).
-- A method that is neither is refused by assert_disposal_accounts_declared, so it is not named twice here.
-- Fixtures: .ifrs9_zero.must_flag, .equity_zero.must_flag (flag 1 each), .valued (passes).
select
    bd.name as business_disposal,
    bd.consolidation_group as consolidation_group,
    bd.disposed_entity as disposed_entity,
    bd.disposal_date as disposal_date,
    'retained_interest_fair_value' as field,
    toString(bd.retained_interest_fair_value) as declared_value,
    if(bd.retained_interest_method = 'none',
       'the stake kept is measured under IFRS 9 at its fair value at the date control is lost, and none is declared: the gain or loss on the disposal is understated by the whole stake (konsolidat#310 K2.5)',
       'the stake kept is an equity-method investment that starts at its fair value at the date control is lost, and none is declared: it would start at nothing (konsolidat#310 K2.5)') as reason
from {{ source('epm_staging', 'business_disposals') }} as bd
where toFloat64(bd.retained_interest_pct) > 0.0
  and bd.retained_interest_method in ('equity', 'none')
  and abs(toFloat64(bd.retained_interest_fair_value)) <= {{ materiality_floor() }}
order by business_disposal
