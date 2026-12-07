{# konsolidat#310 K2.3 (chosen under the 5 Nov 2026 standing rule, no silent gap; NOT Deepak Pai's own pick): a
   Business Disposal that keeps a stake as an associate or joint venture (retained_interest_method 'equity') dated
   before the last day of its period P. gold_business_disposal_journal derecognises the subsidiary in P and books the
   stake at fair value (line 106), but no model picks up the group's equity-method share of the investee's result
   from the day after the disposal to the end of P. IAS 28 applies the equity method from the date significant
   influence starts (IAS 28.32), so that share belongs in P; under 'Whole period' the post-disposal result stays
   consolidated in full instead, and under 'Pro-rate by days' line 105 removes it with nothing in its place. Later
   periods are konsolidat#310 K2.4.

   One row per such disposal: the deal, its group and entity, the disposal date, P (the lowest Regular period that
   holds the date, as the journal finds it: deal_period_holds()), P's last day, the days of P after the disposal,
   the group's declared partial_period_treatment and the stake kept. Not flagged: a disposal on P's last day (no
   days after it), method 'none' (an IFRS 9 financial asset carries no share of the result), a disposal that keeps
   nothing, and a date no Regular period holds (assert_acquisition_accounts_declared names that).

   Severity WARN: the share is usually small against the stake's fair value, and the accountant books it as a
   topside until K2.4. Fixtures: .must_flag.sql (flags 1) and .sql (a last-day 'equity' and a mid-period 'none':
   passes). #}
{{ config(severity='warn') }}

with periods as (
    select
        bd.name as deal,
        any(bd.consolidation_group) as consolidation_group,
        any(bd.disposed_entity) as data_area_id,
        any(bd.disposal_date) as disposal_date,
        any(toFloat64(bd.retained_interest_pct)) as retained_interest_pct,
        argMin(toUInt16(fp.fiscal_year), (toUInt16(fp.fiscal_year), toUInt16(fp.fiscal_period))) as fiscal_year,
        argMin(toUInt16(fp.fiscal_period), (toUInt16(fp.fiscal_year), toUInt16(fp.fiscal_period))) as fiscal_period,
        argMin(fp.end_date, (toUInt16(fp.fiscal_year), toUInt16(fp.fiscal_period))) as period_end
    from {{ source('epm_staging', 'business_disposals') }} as bd
    cross join {{ source('epm_staging', 'fiscal_periods') }} as fp
    where {{ deal_period_holds('fp', 'bd.disposal_date') }}
      and toFloat64(bd.retained_interest_pct) > 0.0
      and bd.retained_interest_method = 'equity'
    group by bd.name
),

root as (
    select consolidation_group, any(partial_period_treatment) as partial_period_treatment
    from {{ source('epm_gold', 'consolidation_groups') }}
    where data_area_id = ''
    group by consolidation_group
)

select
    p.deal as business_disposal,
    p.consolidation_group as consolidation_group,
    p.data_area_id as disposed_entity,
    p.disposal_date as disposal_date,
    p.fiscal_year as fiscal_year,
    p.fiscal_period as fiscal_period,
    p.period_end as period_end,
    dateDiff('day', p.disposal_date, p.period_end) as days_after_disposal,
    coalesce(r.partial_period_treatment, '') as partial_period_treatment,
    p.retained_interest_pct as retained_interest_pct,
    'the equity-method share of the associate''s result after the disposal date is not recognised in the disposal period (IAS 28.32; konsolidat#310 K2.4): book it as a topside' as reason
from periods as p
left join root as r
    on r.consolidation_group = p.consolidation_group
where p.disposal_date < p.period_end
order by business_disposal
