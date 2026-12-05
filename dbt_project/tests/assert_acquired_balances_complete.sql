{{ config(severity='warn') }}
-- konsolidat#198 (design §2/§3, row J10; PR #203 review 5): a submitted Business Combination whose acquired
-- balance sheet (epm_staging.business_combination_acquired_balances, konsol's table: entity currency, Dr
-- positive, Cr negative) does not agree with itself. Two problems, one row per deal and problem:
--   'acquired balance sheet does not sum to zero'          sum(book_amount) over the deal's rows, abs > the entity's materiality floor (half a minor unit of its accounting currency,
--                                                          konsolidat#209 option B; the balances are in the entity's currency):
--                                                          a balance sheet balances; one that does not is
--                                                          missing a line or carries a mistyped amount
--   'main_account is not a posting account of the chart'   a row whose account is not a Published posting leaf
--                                                          of silver_main_accounts (idx named in detail)
-- Both are silent in gold_business_combination_journal: it eliminates the rows the chart flags is_equity (an
-- unknown account is not equity, so its row is simply ignored) and measures the net assets as -(the equity
-- eliminated), so the journal still balances, with the goodwill measured against an equity that does not match
-- the assets and liabilities konsol recorded. Warn severity: the accountant should complete the Business
-- Combination in konsol (design §2: the acquisition-date balance sheet is the document's), the build goes on.
-- A deal with no acquired-balance rows is not named here (it is measured another way, design §3).
-- Fixture: dbt_project/test_fixtures/assert_acquired_balances_complete.must_flag.sql.
with balances as (
    select
        ab.parent as deal,
        toUInt16(ab.idx) as idx,
        ab.main_account as main_account,
        toFloat64(ab.book_amount) as book_amount,
        {# the acquired balances are in the acquired entity's currency (epm_staging.entities); an entity not in
           the registry reads '' (join_use_nulls=0), and the group's reporting currency then names the floor,
           so the key is total. A deal of a group with no root row is dropped by the INNER JOIN and named by
           assert_acquisition_accounts_declared. #}
        if(ec.accounting_currency != '', ec.accounting_currency, rc.reporting_currency) as amount_currency
    from {{ source('epm_staging', 'business_combination_acquired_balances') }} as ab
    inner join {{ source('epm_staging', 'business_combinations') }} as bc
        on bc.name = ab.parent
    inner join (
        select consolidation_group, any(reporting_currency) as reporting_currency
        from {{ source('epm_gold', 'consolidation_groups') }}
        where data_area_id = ''
        group by consolidation_group
    ) as rc
        on rc.consolidation_group = bc.consolidation_group
    left join (
        select data_area_id, any(accounting_currency) as accounting_currency
        from {{ source('epm_staging', 'entities') }}
        group by data_area_id
    ) as ec
        on ec.data_area_id = bc.acquired_entity
),

chart as (
    select main_account_id
    from {{ ref('silver_main_accounts') }}
    where main_account_id != ''
    group by main_account_id
),

unbalanced as (
    select
        deal,
        'acquired balance sheet does not sum to zero' as problem,
        concat('sum(book_amount) = ', toString(round(sum(book_amount), 2)), ' over ', toString(count()), ' rows') as detail
    from balances
    group by deal
    having abs(sum(book_amount)) > {{ currency_materiality_floor('any(amount_currency)') }}
),

unknown_account as (
    select
        b.deal as deal,
        'main_account is not a posting account of the chart' as problem,
        concat(b.main_account, ' (idx ', toString(b.idx), ')') as detail
    from balances as b
    left join chart as ch
        on ch.main_account_id = b.main_account
    where coalesce(ch.main_account_id, '') = ''
)

select deal as business_combination, problem, detail
from (
    select deal, problem, detail from unbalanced
    union all
    select deal, problem, detail from unknown_account
)
order by business_combination, problem, detail
