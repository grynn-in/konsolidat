{{ config(severity='warn') }}
{#
    konsolidat#310 K2.8. STANDING-RULE choice of 7 Dec 2026, NOT Deepak Pai's own pick (the plan of 5 Dec lists "an IFRS 9
    stake held flat" among the standing-rule WARNs).

    A Business Disposal that keeps a stake at retained_interest_method 'none' leaves an IFRS 9 financial asset. The disposal
    journal books it once, at the fair value of the disposal date (line 106, on retained_interest_account). Nothing
    remeasures it afterwards: IFRS 9.5.7.1 takes later changes in fair value through profit or loss (or OCI for an
    elected equity instrument), and the warehouse posts neither. The stake stays at its line 106 amount for as long as
    it is held. This test names each such stake that is still held.

    Still held: the 'none' successor Ownership Period (effective after the disposal date, same group and entity) is open
    (end_date is the open end, 9999-12-31 stored as 2149-06-06). Once the successor ends, the stake is gone and
    nothing is named. The test reads sources only, so it names the stake in every build, not for one period.

    Grain: one row per Business Disposal, as the other disposal-keyed WARNs do (assert_retained_interest_valued,
    assert_retained_associate_share_after_disposal): the fact belongs to the deal, and the same stake held across
    twelve periods would otherwise be twelve identical rows. Columns: business_disposal, consolidation_group,
    disposed_entity, disposal_date, retained_interest_pct, retained_interest_fair_value, reason.

    Fixtures: .must_flag.sql (flags 1) and .ended.sql (the successor ended: passes).
#}
select
    bd.name as business_disposal,
    bd.consolidation_group as consolidation_group,
    bd.disposed_entity as disposed_entity,
    bd.disposal_date as disposal_date,
    toFloat64(bd.retained_interest_pct) as retained_interest_pct,
    toFloat64(bd.retained_interest_fair_value) as retained_interest_fair_value,
    'the stake kept is carried at the fair value of the disposal date; remeasurement under IFRS 9 is not posted (konsolidat#310 K2.8)' as reason
from {{ source('epm_staging', 'business_disposals') }} as bd
where toFloat64(bd.retained_interest_pct) > 0.0
  and bd.retained_interest_method = 'none'
  and (bd.consolidation_group, bd.disposed_entity, bd.disposal_date) in (
      {# the groups and entities with an open 'none' period that starts after the disposal date, joined back on the
         date below: ClickHouse 24.8 has no correlated subqueries #}
      select bd2.consolidation_group, bd2.disposed_entity, bd2.disposal_date
      from {{ source('epm_staging', 'business_disposals') }} as bd2
      inner join {{ source('epm_staging', 'ownership_periods') }} as op
          on op.consolidation_group = bd2.consolidation_group
          and op.data_area_id = bd2.disposed_entity
      where op.consolidation_method = 'none'
        and op.effective_date > bd2.disposal_date
        and op.end_date >= toDate('2149-06-06')
  )
order by business_disposal
