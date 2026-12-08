{{
    config(
        engine='MergeTree()',
        order_by='tuple()'
    )
}}

{# konsol#660 B2, task T1: red stub. The pick-up is not built yet; this relation has the model's shape and no rows. #}
select
    '' as consolidation_group,
    '' as scenario_id,
    '' as cycle,
    '' as layer,
    '' as data_area_id,
    toUInt16(0) as fiscal_year,
    toUInt16(0) as fiscal_period,
    '' as main_account,
    '' as account_name,
    '' as reporting_currency,
    toFloat64(0) as amount,
    'equity_method' as adjustment_type,
    '' as journal_id
where 0
