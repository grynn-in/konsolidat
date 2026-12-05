-- konsolidat#198 (design §1/§1a, row J7): a submitted Business Combination whose group has not declared
-- something the acquisition journal needs. gold_business_combination_journal never assumes an account code
-- or a policy (design §1: "dbt never assumes a code"), so an undeclared field either drops the deal (no root
-- row, no calendar period) or posts to main_account '' / reads the policy as its fallback. Both are silent;
-- this test stops the build and names them: one row per deal and field, with the value found and why it is
-- not acceptable. Fixture: dbt_project/test_fixtures/assert_acquisition_accounts_declared.must_flag.sql.
--
-- What is required, and when (design §1 "Required when"; §1a "every setting is required once the group has
-- a Business Combination; there are no defaults"):
--   root_row                     the group's root row in epm_gold.consolidation_groups (data_area_id = ''),
--                                where konsol syncs the accounts and the policy; without it nothing else
--                                of the group is checked (one line says it all)
--   acquisition_period           a Regular epm_staging.fiscal_periods row spanning acquisition_date
--   accounting_framework         IFRS | US GAAP | Local
--   nci_measurement              partial | full, the DEAL's (konsol#205: its override or the group's value,
--                                resolved by konsol into business_combinations), when share_acquired_pct < 100
--                                (at 100% the journal posts no NCI)
--   nci_fair_value               > 0 when the deal's nci_measurement = 'full' and share_acquired_pct < 100
--                                (konsol#204: line (5) is this declared figure; undeclared it would post NCI 0)
--   goodwill_treatment           Impairment only | Amortise
--   acquisition_costs_treatment  Expense | Capitalise
--   measurement_period           Off | 12 months
--   bargain_purchase             Recognise gain | Refuse
--                                (a policy must be present AND one of its options: the journal reads any
--                                other value as 'partial' / 'Expense' / 'Recognise gain', the fallback
--                                this test stops)
--   goodwill_amortisation_years > 0 and goodwill_amortisation_expense_account
--                                                when goodwill_treatment = 'Amortise'
--   goodwill_account, investment_account         when total_consideration > 0
--   fair_value_adjustment_account                when the header or an acquired-balance row carries a
--                                                fair-value adjustment
--   nci_account                                  when share_acquired_pct < 100
--   bargain_purchase_gain_account                when konsol's Result shows a bargain (goodwill < 0 or
--                                                bargain_purchase_gain > 0) under 'Recognise gain'
--   disposal_proceeds_account                    when the deal has acquisition costs (the account the group
--                                                settles deal cash through; the journal's settlement side)
--   acquisition_costs_account                    when it has costs and acquisition_costs_treatment = 'Expense'
--   is_retained_earnings                         the chart flags a retained-earnings account
--                                                (silver_main_accounts.is_retained_earnings) when the entity
--                                                has trial-balance rows before the acquisition period: line
--                                                (0)'s balancing line goes there
-- A declared account must also be a Published posting leaf of the chart (silver_main_accounts): the journal
-- would otherwise post to a code the chart does not know.
--
-- Partial-share deals (share_acquired_pct < 100) are accepted since konsolidat#204 (a) (konsol#117 pair 2,
-- 8 Nov 2026): layer 1 carries a controlled subsidiary at 100% and the NCI attribution layer carries the
-- minority's share of its result, so the IFRS 3 template's NCI line is no longer counted twice. What a partial
-- share needs is declared above (nci_account, and nci_fair_value for a 'full' deal).
--
-- Refused by name (konsol#117 pair 3, row K3): a business combination into a joint operation, i.e. an acquired
-- entity whose ownership_periods say 'proportional' at the deal (its own link, or a step from one). One row, field
-- consolidation_method, whatever else the deal declares:
--   a business combination into a joint operation (consolidation_method proportional) is not implemented (IFRS 11.21A): record the interest as an Ownership Period
-- The acquisition journal builds goodwill and an NCI line for a controlled subsidiary; IFRS 11.21A (an interest in
-- a joint operation that is a business) is a different accounting, and a joint operation carries no NCI at all.
-- An entity with no ownership period is not a joint operation here. Fixtures: .joint_operation.must_flag,
-- .joint_operation_step.must_flag (a step on a period's first day), .joint_operation_gap (a whole period between: passes).
--
-- Not checked here: konsol's framework constraints (US GAAP -> full NCI, IFRS -> Impairment only, Local ->
-- framework_note) are the document's validate() rules; the warehouse posts what is declared. The disposal
-- journal's accounts are assert_disposal_accounts_declared's (row J10); a duplicated root row is
-- assert_consolidation_group_root_unique's (the root CTE below reads any() per column, as the journals do).
with root as (
    select
        consolidation_group,
        count() as n_root,
        any(accounting_framework) as accounting_framework,
        any(goodwill_treatment) as goodwill_treatment,
        any(goodwill_amortisation_years) as goodwill_amortisation_years,
        any(acquisition_costs_treatment) as acquisition_costs_treatment,
        any(measurement_period) as measurement_period,
        any(bargain_purchase) as bargain_purchase,
        any(goodwill_account) as goodwill_account,
        any(fair_value_adjustment_account) as fair_value_adjustment_account,
        any(investment_account) as investment_account,
        any(nci_account) as nci_account,
        any(bargain_purchase_gain_account) as bargain_purchase_gain_account,
        any(disposal_proceeds_account) as disposal_proceeds_account,
        any(goodwill_amortisation_expense_account) as goodwill_amortisation_expense_account,
        any(acquisition_costs_account) as acquisition_costs_account
    from {{ source('epm_gold', 'consolidation_groups') }}
    where data_area_id = ''
    group by consolidation_group
),

-- the calendar period holding the acquisition date, as the journal finds it (span, never month)
deal_period as (
    select
        bc.name as deal,
        count() as n_periods,
        argMin(toUInt16(fp.fiscal_year), (toUInt16(fp.fiscal_year), toUInt16(fp.fiscal_period))) as fiscal_year,
        argMin(toUInt16(fp.fiscal_period), (toUInt16(fp.fiscal_year), toUInt16(fp.fiscal_period))) as fiscal_period
    from {{ source('epm_staging', 'business_combinations') }} as bc
    cross join {{ source('epm_staging', 'fiscal_periods') }} as fp
    where {{ deal_period_holds('fp', 'bc.acquisition_date') }}
    group by bc.name
),

-- the acquired entity's method, read from epm_staging.ownership_periods (konsol#117 pair 3 review, finding B), not
-- from gold_entity_ownership: that table resolves each period at its FIRST day, has rows only for periods with
-- trial-balance data, and resolves a sub-group held at equity at the root, so it misses a step dated on a period's
-- first day, an entity with no trial balance yet, and a joint operation inside an equity-held sub-group.
-- A deal is into a joint operation when
--   (a) its own link is proportional: a period of the acquired entity in the group that starts on the acquisition
--       date (ownership_periods carries no document name; business_combinations.ownership_period names the
--       konsol document, so the match is group + entity + effective_date, any owner), or
--   (b) it is a STEP from a joint operation: a proportional period of the entity, any owner, that starts before the
--       acquisition date and whose window reaches back to the first day of the fiscal period BEFORE the deal's
--       period (gold_entity_ownership resolves a period at its first day, so a joint operation ending 15 March
--       leaves March proportional and April full: the mixed-share step). A whole period between the joint operation's end and
--       the deal means the entity left the group and re-enters by a deal: not a step, not refused.
deal_window as (
    select
        d.name as deal,
        min(cur.start_date) as cur_start,
        countIf(prev.period_type = 'Regular' and prev.end_date = subtractDays(cur.start_date, 1)) as n_prev,
        minIf(prev.start_date, prev.period_type = 'Regular') as prev_start
    from {{ source('epm_staging', 'business_combinations') }} as d
    cross join {{ source('epm_staging', 'fiscal_periods') }} as cur
    left join {{ source('epm_staging', 'fiscal_periods') }} as prev
        on prev.end_date = subtractDays(cur.start_date, 1)
    where {{ deal_period_holds('cur', 'd.acquisition_date') }}
    group by d.name
),

joint_operation as (
    select
        bc.name as deal,
        toUInt8(countIf(op.consolidation_method = 'proportional' and op.effective_date = bc.acquisition_date) > 0
                or countIf(op.consolidation_method = 'proportional'
                           and op.effective_date < bc.acquisition_date
                           and op.end_date >= if(w.n_prev > 0, w.prev_start, w.cur_start)) > 0) as is_joint_operation
    from {{ source('epm_staging', 'business_combinations') }} as bc
    inner join {{ source('epm_staging', 'ownership_periods') }} as op
        on op.consolidation_group = bc.consolidation_group
        and op.data_area_id = bc.acquired_entity
    inner join deal_window as w
        on w.deal = bc.name
    group by bc.name
),

-- plus the RESOLVED method (konsol#117 pair 3 review, finding J): a group can DECLARE an entity proportional in
-- consolidation_method_declarations while its links say full/equity, so ownership_periods hold no proportional row. The
-- method of the earliest gold_entity_ownership row at or after the deal period that holds the entity
-- (effective_ownership_pct > 0) catches that case; the ownership_periods checks above catch the cases this table misses.
joint_operation_resolved as (
    select
        dp.deal as deal,
        argMin(toUInt8(eo.consolidation_method = 'proportional'),
               toUInt32(eo.fiscal_year) * 1000 + eo.fiscal_period) as is_joint_operation
    from deal_period as dp
    inner join {{ source('epm_staging', 'business_combinations') }} as bc
        on bc.name = dp.deal
    inner join {{ ref('gold_entity_ownership') }} as eo
        on eo.consolidation_group = bc.consolidation_group
        and eo.data_area_id = bc.acquired_entity
    where toUInt32(eo.fiscal_year) * 1000 + eo.fiscal_period >= toUInt32(dp.fiscal_year) * 1000 + dp.fiscal_period
      and eo.effective_ownership_pct > 0
    group by dp.deal
),

balance_fva as (
    select parent, sum(abs(toFloat64(fair_value_adjustment))) as fva_abs
    from {{ source('epm_staging', 'business_combination_acquired_balances') }}
    group by parent
),

costs as (
    select parent, count() as n_costs
    from {{ source('epm_staging', 'business_combination_costs') }}
    group by parent
),

deals_base as (
    select
        bc.name as deal,
        bc.consolidation_group as consolidation_group,
        bc.acquired_entity as acquired_entity,
        bc.acquisition_date as acquisition_date,
        toFloat64(bc.total_consideration) as total_consideration,
        toFloat64(bc.share_acquired_pct) as share_acquired_pct,
        bc.nci_measurement as nci_measurement,
        toFloat64(bc.nci_fair_value) as nci_fair_value,
        toFloat64(bc.fair_value_adjustments) as header_fva,
        toFloat64(bc.goodwill) as header_goodwill,
        toFloat64(bc.bargain_purchase_gain) as header_bargain_gain,
        toUInt64(coalesce(dp.n_periods, 0)) as n_periods,
        toUInt16(coalesce(dp.fiscal_year, 0)) as fiscal_year,
        toUInt16(coalesce(dp.fiscal_period, 0)) as fiscal_period,
        toUInt8(greatest(coalesce(jo.is_joint_operation, 0), coalesce(jr.is_joint_operation, 0))) as is_joint_operation
    from {{ source('epm_staging', 'business_combinations') }} as bc
    left join deal_period as dp
        on dp.deal = bc.name
    left join joint_operation as jo
        on jo.deal = bc.name
    left join joint_operation_resolved as jr
        on jr.deal = bc.name
),

-- trial-balance rows of the entity before the acquisition period: line (0) will be posted
history as (
    select d.deal as deal, count() as n_rows
    from deals_base as d
    inner join {{ ref('gold_trial_balance') }} as tb
        on tb.data_area_id = d.acquired_entity
    where d.n_periods > 0
      and (toUInt16(tb.fiscal_year), toUInt16(tb.fiscal_period)) < (d.fiscal_year, d.fiscal_period)
    group by d.deal
),

chart as (
    select main_account_id
    from {{ ref('silver_main_accounts') }}
    where main_account_id != ''
    group by main_account_id
),

-- one row per deal with everything the checks read; a join miss reads '' / 0 under either join_use_nulls
deals as (
    select
        d.deal as deal,
        d.consolidation_group as consolidation_group,
        d.acquired_entity as acquired_entity,
        d.acquisition_date as acquisition_date,
        d.total_consideration as total_consideration,
        d.share_acquired_pct as share_acquired_pct,
        d.header_fva as header_fva,
        d.header_goodwill as header_goodwill,
        d.header_bargain_gain as header_bargain_gain,
        d.n_periods as n_periods,
        toUInt8(coalesce(r.n_root, 0) > 0) as has_root,
        coalesce(r.accounting_framework, '') as accounting_framework,
        d.nci_measurement as nci_measurement,
        d.nci_fair_value as nci_fair_value,
        d.is_joint_operation as is_joint_operation,
        coalesce(r.goodwill_treatment, '') as goodwill_treatment,
        coalesce(r.goodwill_amortisation_years, 0) as goodwill_amortisation_years,
        coalesce(r.acquisition_costs_treatment, '') as acquisition_costs_treatment,
        coalesce(r.measurement_period, '') as measurement_period,
        coalesce(r.bargain_purchase, '') as bargain_purchase,
        coalesce(r.goodwill_account, '') as goodwill_account,
        coalesce(r.fair_value_adjustment_account, '') as fair_value_adjustment_account,
        coalesce(r.investment_account, '') as investment_account,
        coalesce(r.nci_account, '') as nci_account,
        coalesce(r.bargain_purchase_gain_account, '') as bargain_purchase_gain_account,
        coalesce(r.disposal_proceeds_account, '') as disposal_proceeds_account,
        coalesce(r.goodwill_amortisation_expense_account, '') as goodwill_amortisation_expense_account,
        coalesce(r.acquisition_costs_account, '') as acquisition_costs_account,
        coalesce(bf.fva_abs, 0.0) as balance_fva_abs,
        coalesce(c.n_costs, 0) as n_costs,
        coalesce(h.n_rows, 0) as n_history,
        (select anyIf(main_account_id, is_retained_earnings = 1) from {{ ref('silver_main_accounts') }}) as retained_account,
        {# konsolidat#209 option B: the group's floor, read through the relation rather than the throwing
           lookup, because a deal whose group has no root row (has_root = 0) is exactly what this test names
           and must not error. has_floor = 0 on a miss (join_use_nulls=0 reads 0 for the floor); a root with
           no resolvable currency is refused by assert_materiality_floor_resolved, so the FVA and bargain rows
           are judged only when the floor resolved. #}
        toUInt8(mf.consolidation_group != '') as has_floor,
        mf.effective_floor as group_floor
    from deals_base as d
    left join root as r
        on r.consolidation_group = d.consolidation_group
    left join {{ group_materiality_floors() }} as mf
        on mf.consolidation_group = d.consolidation_group
    left join balance_fva as bf
        on bf.parent = d.deal
    left join costs as c
        on c.parent = d.deal
    left join history as h
        on h.deal = d.deal
),

-- one row per deal and field: what is declared, whether the deal needs it, the allowed options
checks as (
    select
        deal,
        consolidation_group,
        acquired_entity,
        acquisition_date,
        field,
        value,
        required,
        options,
        is_account,
        is_refusal
    from deals
    array join
        ['root_row', 'acquisition_period',
         'accounting_framework', 'nci_measurement', 'goodwill_treatment', 'acquisition_costs_treatment',
         'measurement_period', 'bargain_purchase',
         'goodwill_amortisation_years', 'goodwill_amortisation_expense_account',
         'goodwill_account', 'investment_account', 'fair_value_adjustment_account', 'nci_account',
         'bargain_purchase_gain_account', 'disposal_proceeds_account', 'acquisition_costs_account',
         'is_retained_earnings',
         'nci_fair_value', 'consolidation_method'] as field,
        [if(has_root = 1, 'declared', ''), if(n_periods > 0, 'declared', ''),
         accounting_framework, nci_measurement, goodwill_treatment, acquisition_costs_treatment,
         measurement_period, bargain_purchase,
         if(goodwill_amortisation_years > 0, toString(goodwill_amortisation_years), ''), goodwill_amortisation_expense_account,
         goodwill_account, investment_account, fair_value_adjustment_account, nci_account,
         bargain_purchase_gain_account, disposal_proceeds_account, acquisition_costs_account,
         retained_account,
         if(nci_fair_value > 0.0, toString(nci_fair_value), ''),
         if(is_joint_operation = 1, 'proportional', 'not proportional')] as value,
        -- nci_measurement and nci_fair_value are the deal's own columns (konsol#204/#205), required whatever
        -- the root row declares
        [toUInt8(1), toUInt8(1),
         has_root, toUInt8(share_acquired_pct < 100.0), has_root, has_root,
         has_root, has_root,
         toUInt8(has_root = 1 and goodwill_treatment = 'Amortise'), toUInt8(has_root = 1 and goodwill_treatment = 'Amortise'),
         toUInt8(has_root = 1 and total_consideration > 0.0), toUInt8(has_root = 1 and total_consideration > 0.0),
         toUInt8(has_root = 1 and has_floor = 1 and (abs(header_fva) > group_floor or balance_fva_abs > group_floor)),
         toUInt8(has_root = 1 and share_acquired_pct < 100.0),
         toUInt8(has_root = 1 and has_floor = 1 and bargain_purchase = 'Recognise gain' and (header_goodwill < -group_floor or header_bargain_gain > group_floor)),
         toUInt8(has_root = 1 and n_costs > 0),
         toUInt8(has_root = 1 and n_costs > 0 and acquisition_costs_treatment = 'Expense'),
         toUInt8(has_root = 1 and n_history > 0),
         toUInt8(share_acquired_pct < 100.0 and nci_measurement = 'full'),
         is_joint_operation] as required,
        [emptyArrayString(), emptyArrayString(),
         ['IFRS', 'US GAAP', 'Local'], ['partial', 'full'], ['Impairment only', 'Amortise'], ['Expense', 'Capitalise'],
         ['Off', '12 months'], ['Recognise gain', 'Refuse'],
         emptyArrayString(), emptyArrayString(),
         emptyArrayString(), emptyArrayString(), emptyArrayString(), emptyArrayString(),
         emptyArrayString(), emptyArrayString(), emptyArrayString(),
         emptyArrayString(),
         emptyArrayString(), emptyArrayString()] as options,
        [0, 0,
         0, 0, 0, 0,
         0, 0,
         0, 1,
         1, 1, 1, 1,
         1, 1, 1,
         1,
         0, 0] as is_account,
        -- the joint-operation refusal (konsol#117 pair 3, row K3): the value is present, the deal is still refused
        [0, 0,
         0, 0, 0, 0,
         0, 0,
         0, 0,
         0, 0, 0, 0,
         0, 0, 0,
         0,
         0, 1] as is_refusal
),

judged as (
    select
        c.deal as deal,
        c.consolidation_group as consolidation_group,
        c.acquired_entity as acquired_entity,
        c.acquisition_date as acquisition_date,
        c.field as field,
        c.value as declared_value,
        multiIf(
            c.required = 0, '',
            c.is_refusal = 1, 'a business combination into a joint operation (consolidation_method proportional) is not implemented (IFRS 11.21A): record the interest as an Ownership Period',
            c.value = '', 'missing',
            length(c.options) > 0 and not has(c.options, c.value), concat('not a declared option: ', arrayStringConcat(c.options, ' | ')),
            c.is_account = 1 and coalesce(ch.main_account_id, '') = '', 'not a posting account of the chart',
            ''
        ) as reason
    from checks as c
    left join chart as ch
        on ch.main_account_id = c.value
)

select
    deal as business_combination,
    consolidation_group,
    acquired_entity,
    acquisition_date,
    field,
    declared_value,
    reason
from judged
where reason != ''
order by business_combination, field
