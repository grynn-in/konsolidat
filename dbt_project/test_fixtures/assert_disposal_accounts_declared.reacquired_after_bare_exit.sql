-- gate: build gold_entity_ownership gold_ownership_exits assert_disposal_accounts_declared
-- gate: expect assert_disposal_accounts_declared pass
-- konsolidat#310 Q3 B, PR #424 re-review round 3, finding 2. Chosen under the 5 Nov 2026 standing rule, NOT Deepak
-- Pai's own pick: a bare exit ends a stint too. ZZRS, 70% full in ZZRG: BC1 on 2022-01-01; its link ends bare on
-- 2023-06-30 (an exit, no Business Disposal); the group buys 70% again by BC2 on 2024-03-10 and sells it the same
-- day (BD). BC2 is the acquisition of the holding BD sells, not a re-acquisition after it. On 5b625cc the stint
-- started after the previous DISPOSAL only (none), so BC1 was taken as the stint's acquisition and BC2, dated on the
-- disposal date, was flagged as a same_period_event. Expect pass.
-- Inputs named so they exist (empty): epm_staging.consolidation_adjustments, epm_staging.ic_balances,
-- epm_staging.ic_elimination_rules, epm_staging.intercompany_accounts, epm_staging.historical_equity_rates.
ALTER TABLE epm_gold.consolidation_groups ADD COLUMN IF NOT EXISTS nci_measurement String DEFAULT '';
ALTER TABLE epm_gold.consolidation_groups ADD COLUMN IF NOT EXISTS accounting_framework String DEFAULT '';
ALTER TABLE epm_gold.consolidation_groups ADD COLUMN IF NOT EXISTS framework_note String DEFAULT '';
ALTER TABLE epm_gold.consolidation_groups ADD COLUMN IF NOT EXISTS goodwill_treatment String DEFAULT '';
ALTER TABLE epm_gold.consolidation_groups ADD COLUMN IF NOT EXISTS goodwill_amortisation_years UInt16 DEFAULT 0;
ALTER TABLE epm_gold.consolidation_groups ADD COLUMN IF NOT EXISTS acquisition_costs_treatment String DEFAULT '';
ALTER TABLE epm_gold.consolidation_groups ADD COLUMN IF NOT EXISTS measurement_period String DEFAULT '';
ALTER TABLE epm_gold.consolidation_groups ADD COLUMN IF NOT EXISTS bargain_purchase String DEFAULT '';
ALTER TABLE epm_gold.consolidation_groups ADD COLUMN IF NOT EXISTS goodwill_account String DEFAULT '';
ALTER TABLE epm_gold.consolidation_groups ADD COLUMN IF NOT EXISTS fair_value_adjustment_account String DEFAULT '';
ALTER TABLE epm_gold.consolidation_groups ADD COLUMN IF NOT EXISTS investment_account String DEFAULT '';
ALTER TABLE epm_gold.consolidation_groups ADD COLUMN IF NOT EXISTS nci_account String DEFAULT '';
ALTER TABLE epm_gold.consolidation_groups ADD COLUMN IF NOT EXISTS bargain_purchase_gain_account String DEFAULT '';
ALTER TABLE epm_gold.consolidation_groups ADD COLUMN IF NOT EXISTS disposal_gain_loss_account String DEFAULT '';
ALTER TABLE epm_gold.consolidation_groups ADD COLUMN IF NOT EXISTS disposal_proceeds_account String DEFAULT '';
ALTER TABLE epm_gold.consolidation_groups ADD COLUMN IF NOT EXISTS goodwill_amortisation_expense_account String DEFAULT '';
ALTER TABLE epm_gold.consolidation_groups ADD COLUMN IF NOT EXISTS acquisition_costs_account String DEFAULT '';
ALTER TABLE epm_gold.consolidation_groups ADD COLUMN IF NOT EXISTS ic_difference_account String DEFAULT '';
ALTER TABLE epm_gold.consolidation_groups ADD COLUMN IF NOT EXISTS ic_difference_tolerance Float64 DEFAULT 0;
ALTER TABLE epm_gold.consolidation_groups ADD COLUMN IF NOT EXISTS partial_period_treatment String DEFAULT '';
ALTER TABLE epm_gold.consolidation_groups ADD COLUMN IF NOT EXISTS exit_gain_loss_account String DEFAULT '';
ALTER TABLE epm_staging.consolidation_ancestry ADD COLUMN IF NOT EXISTS path_id String, ADD COLUMN IF NOT EXISTS link_owner_group String, ADD COLUMN IF NOT EXISTS link_owner_data_area_id String;
ALTER TABLE epm_staging.ownership_periods ADD COLUMN IF NOT EXISTS owner_group String, ADD COLUMN IF NOT EXISTS owner_data_area_id String, MODIFY ORDER BY (consolidation_group, data_area_id, effective_date, owner_group, owner_data_area_id);
CREATE TABLE IF NOT EXISTS epm_staging.consolidation_method_declarations (consolidation_group String, data_area_id String, consolidation_method String, effective_date Date, end_date Date DEFAULT '9999-12-31', reason String, updated_at DateTime DEFAULT now()) ENGINE = ReplacingMergeTree(updated_at) ORDER BY (consolidation_group, data_area_id, effective_date);
CREATE TABLE IF NOT EXISTS epm_staging.business_combinations (name String, consolidation_group String, acquired_entity String, acquisition_date Date, share_acquired_pct Float64, consideration_currency String, total_consideration Float64, net_assets_acquired Float64, fair_value_adjustments Float64, goodwill Float64, bargain_purchase_gain Float64, nci_at_acquisition Float64, ownership_period String) ENGINE = MergeTree ORDER BY name;
ALTER TABLE epm_staging.business_combinations ADD COLUMN IF NOT EXISTS nci_measurement String DEFAULT '';
ALTER TABLE epm_staging.business_combinations ADD COLUMN IF NOT EXISTS nci_fair_value Float64 DEFAULT 0;
CREATE TABLE IF NOT EXISTS epm_staging.business_combination_consideration (parent String, idx UInt16, component String, amount Float64, currency String, settlement_date Date, description String) ENGINE = MergeTree ORDER BY (parent, idx);
CREATE TABLE IF NOT EXISTS epm_staging.business_combination_acquired_balances (parent String, idx UInt16, main_account String, book_amount Float64, fair_value_adjustment Float64, note String) ENGINE = MergeTree ORDER BY (parent, idx);
CREATE TABLE IF NOT EXISTS epm_staging.business_combination_costs (parent String, idx UInt16, kind String, amount Float64, currency String, description String) ENGINE = MergeTree ORDER BY (parent, idx);
CREATE TABLE IF NOT EXISTS epm_staging.business_disposals (name String, consolidation_group String, disposed_entity String, disposal_date Date, share_disposed_pct Float64, retained_interest_pct Float64, proceeds_currency String, total_proceeds Float64, ownership_period String) ENGINE = MergeTree ORDER BY name;
CREATE TABLE IF NOT EXISTS epm_staging.business_disposal_proceeds (parent String, idx UInt16, component String, amount Float64, currency String, settlement_date Date, description String) ENGINE = MergeTree ORDER BY (parent, idx);
ALTER TABLE epm_gold.gold_trial_balance_by_partner ADD COLUMN IF NOT EXISTS is_year_end_close UInt8 DEFAULT 0;
INSERT INTO epm_staging.consolidation_ancestry
  (consolidation_group, data_area_id, link_group, link_data_area_id, link_depth, depth, path, path_id, link_owner_group, link_owner_data_area_id)
VALUES
  ('ZZRG', 'ZZRS', 'ZZRG', 'ZZRS', 1, 1, 'ZZRG/ZZRS', 'ZZRG/ZZRS', 'ZZRG', '');
INSERT INTO epm_staging.consolidation_hierarchy
  (consolidation_group, data_area_id, parent_group, hierarchy_level, path)
VALUES
  ('ZZRG', 'ZZRS', '', 1, 'ZZRG');
INSERT INTO epm_staging.ownership_periods
  (consolidation_group, data_area_id, effective_date, end_date, ownership_pct, consolidation_method, owner_group, owner_data_area_id, is_disposal, disposal_date)
VALUES
  ('ZZRG', 'ZZRS', '2022-01-01', '2023-06-30', 70, 'full', 'ZZRG', '', 0, '9999-12-31'),
  ('ZZRG', 'ZZRS', '2024-03-10', '2024-03-10', 70, 'full', 'ZZRG', '', 1, '2024-03-10');
INSERT INTO epm_staging.entities
  (data_area_id, entity_name, parent_entity, is_group, status, accounting_currency, country, erp_source)
VALUES
  ('ZZRS', 'ZZ Disposed Subsidiary', 'ZZRG', 0, 'Active', 'EUR', 'DE', '');
INSERT INTO epm_silver.silver_entity_currencies
  (data_area_id, accounting_currency)
VALUES
  ('ZZRS', 'EUR');
INSERT INTO epm_silver.silver_main_accounts
  (main_account_id, account_name, account_type, account_type_name, is_pnl, is_balance_sheet, is_equity, fx_method, is_posting, is_retained_earnings, uses_historical_rate)
VALUES
  ('ZZ1000', 'ZZ cash', 'Asset', 'Asset', 0, 1, 0, 'closing', 1, 0, 0),
  ('ZZ1100', 'ZZ receivables', 'Asset', 'Asset', 0, 1, 0, 'closing', 1, 0, 0),
  ('ZZ1420', 'ZZ plant', 'Asset', 'Asset', 0, 1, 0, 'closing', 1, 0, 0),
  ('ZZ1800', 'ZZ goodwill', 'Asset', 'Asset', 0, 1, 0, 'closing', 1, 0, 0),
  ('ZZ1900', 'ZZ fair value adjustments', 'Asset', 'Asset', 0, 1, 0, 'closing', 1, 0, 0),
  ('ZZ2100', 'ZZ payables', 'Liability', 'Liability', 0, 1, 0, 'closing', 1, 0, 0),
  ('ZZ3000', 'ZZ share capital', 'Equity', 'Equity', 0, 1, 1, 'closing', 1, 0, 0),
  ('ZZ3100', 'ZZ retained earnings', 'Equity', 'Equity', 0, 1, 1, 'closing', 1, 1, 0),
  ('ZZ3400', 'ZZ non-controlling interest', 'Equity', 'Equity', 0, 1, 1, 'closing', 1, 0, 0),
  ('ZZ3500', 'ZZ investment in subsidiaries', 'Asset', 'Asset', 0, 1, 0, 'closing', 1, 0, 0),
  ('ZZ4000', 'ZZ revenue', 'Revenue', 'Revenue', 1, 0, 0, 'average', 1, 0, 0),
  ('ZZ4950', 'ZZ gain or loss on disposal', 'Revenue', 'Revenue', 1, 0, 0, 'average', 1, 0, 0),
  ('ZZ6900', 'ZZ goodwill amortisation', 'Expense', 'Expense', 1, 0, 0, 'average', 1, 0, 0);
INSERT INTO epm_gold.consolidation_groups
  (consolidation_group, data_area_id, entity_name, reporting_currency,
   nci_measurement, accounting_framework, goodwill_treatment, acquisition_costs_treatment, measurement_period, bargain_purchase,
   goodwill_account, fair_value_adjustment_account, investment_account, nci_account, bargain_purchase_gain_account,
   disposal_gain_loss_account, disposal_proceeds_account, partial_period_treatment, exit_gain_loss_account,
   goodwill_amortisation_expense_account, goodwill_amortisation_years)
VALUES
  ('ZZRG', '', 'ZZ Disposal Group', 'USD', 'partial', 'IFRS', 'Impairment only', 'Expense', 'Off', 'Recognise gain', 'ZZ1800', 'ZZ1900', 'ZZ3500', 'ZZ3400', '', 'ZZ4950', 'ZZ1000', 'Whole period', '', 'ZZ6900', 0),
  ('ZZRG', 'ZZRS', 'ZZ Disposed Subsidiary', 'USD', '', '', '', '', '', '', '', '', '', '', '', '', '', '', '', '', 0);
INSERT INTO epm_gold.currencies
  (currency_code, currency_name, symbol, minor_unit, usd_log10)
VALUES
  ('USD', 'US Dollar', '$', 2, 0),
  ('EUR', 'Euro', 'E', 2, 0);
INSERT INTO epm_staging.fiscal_periods
  (fiscal_year, fiscal_period, period_code, period_label, period_type, start_date, end_date, quarter, status)
VALUES
  (2022, 1, 'FY2022-P01', 'Jan 2022', 'Regular', '2022-01-01', '2022-01-31', 'Q1', 'Open'),
  (2022, 2, 'FY2022-P02', 'Feb 2022', 'Regular', '2022-02-01', '2022-02-28', 'Q1', 'Open'),
  (2022, 3, 'FY2022-P03', 'Mar 2022', 'Regular', '2022-03-01', '2022-03-31', 'Q1', 'Open'),
  (2022, 4, 'FY2022-P04', 'Apr 2022', 'Regular', '2022-04-01', '2022-04-30', 'Q2', 'Open'),
  (2022, 5, 'FY2022-P05', 'May 2022', 'Regular', '2022-05-01', '2022-05-31', 'Q2', 'Open'),
  (2022, 6, 'FY2022-P06', 'Jun 2022', 'Regular', '2022-06-01', '2022-06-30', 'Q2', 'Open'),
  (2022, 7, 'FY2022-P07', 'Jul 2022', 'Regular', '2022-07-01', '2022-07-31', 'Q3', 'Open'),
  (2022, 8, 'FY2022-P08', 'Aug 2022', 'Regular', '2022-08-01', '2022-08-31', 'Q3', 'Open'),
  (2022, 9, 'FY2022-P09', 'Sep 2022', 'Regular', '2022-09-01', '2022-09-30', 'Q3', 'Open'),
  (2022, 10, 'FY2022-P10', 'Oct 2022', 'Regular', '2022-10-01', '2022-10-31', 'Q4', 'Open'),
  (2022, 11, 'FY2022-P11', 'Nov 2022', 'Regular', '2022-11-01', '2022-11-30', 'Q4', 'Open'),
  (2022, 12, 'FY2022-P12', 'Dec 2022', 'Regular', '2022-12-01', '2022-12-31', 'Q4', 'Open'),
  (2023, 1, 'FY2023-P01', 'Jan 2023', 'Regular', '2023-01-01', '2023-01-31', 'Q1', 'Open'),
  (2023, 2, 'FY2023-P02', 'Feb 2023', 'Regular', '2023-02-01', '2023-02-28', 'Q1', 'Open'),
  (2023, 3, 'FY2023-P03', 'Mar 2023', 'Regular', '2023-03-01', '2023-03-31', 'Q1', 'Open'),
  (2023, 4, 'FY2023-P04', 'Apr 2023', 'Regular', '2023-04-01', '2023-04-30', 'Q2', 'Open'),
  (2023, 5, 'FY2023-P05', 'May 2023', 'Regular', '2023-05-01', '2023-05-31', 'Q2', 'Open'),
  (2023, 6, 'FY2023-P06', 'Jun 2023', 'Regular', '2023-06-01', '2023-06-30', 'Q2', 'Open'),
  (2023, 7, 'FY2023-P07', 'Jul 2023', 'Regular', '2023-07-01', '2023-07-31', 'Q3', 'Open'),
  (2023, 8, 'FY2023-P08', 'Aug 2023', 'Regular', '2023-08-01', '2023-08-31', 'Q3', 'Open'),
  (2023, 9, 'FY2023-P09', 'Sep 2023', 'Regular', '2023-09-01', '2023-09-30', 'Q3', 'Open'),
  (2023, 10, 'FY2023-P10', 'Oct 2023', 'Regular', '2023-10-01', '2023-10-31', 'Q4', 'Open'),
  (2023, 11, 'FY2023-P11', 'Nov 2023', 'Regular', '2023-11-01', '2023-11-30', 'Q4', 'Open'),
  (2023, 12, 'FY2023-P12', 'Dec 2023', 'Regular', '2023-12-01', '2023-12-31', 'Q4', 'Open'),
  (2024, 1, 'FY2024-P01', 'Jan 2024', 'Regular', '2024-01-01', '2024-01-31', 'Q1', 'Open'),
  (2024, 2, 'FY2024-P02', 'Feb 2024', 'Regular', '2024-02-01', '2024-02-29', 'Q1', 'Open'),
  (2024, 3, 'FY2024-P03', 'Mar 2024', 'Regular', '2024-03-01', '2024-03-31', 'Q1', 'Open');
-- konsol#348 S4-Q7 (a): the one Rate Set flagged Is Actuals.
INSERT INTO epm_staging.rate_sets
  (rate_set, label, is_actuals)
VALUES
  ('ZZACT', 'ZZ actuals', 1);
-- The live rate tables may predate konsol#348's rate_set: add it to the scratch clones first.
ALTER TABLE epm_staging.group_exchange_rates ADD COLUMN IF NOT EXISTS rate_set String;
INSERT INTO epm_staging.group_exchange_rates
  (to_currency, from_currency, fiscal_year, fiscal_period, rate_type, rate, document, rate_set)
VALUES
  ('USD', 'EUR', 2022, 1, 'Closing', 1.0, 'ZZ-GER-2022-01', 'ZZACT'),
  ('USD', 'EUR', 2022, 1, 'Average', 1.0, 'ZZ-GER-2022-01', 'ZZACT'),
  ('USD', 'EUR', 2022, 2, 'Closing', 1.0, 'ZZ-GER-2022-02', 'ZZACT'),
  ('USD', 'EUR', 2022, 2, 'Average', 1.0, 'ZZ-GER-2022-02', 'ZZACT'),
  ('USD', 'EUR', 2022, 3, 'Closing', 1.0, 'ZZ-GER-2022-03', 'ZZACT'),
  ('USD', 'EUR', 2022, 3, 'Average', 1.0, 'ZZ-GER-2022-03', 'ZZACT'),
  ('USD', 'EUR', 2022, 4, 'Closing', 1.0, 'ZZ-GER-2022-04', 'ZZACT'),
  ('USD', 'EUR', 2022, 4, 'Average', 1.0, 'ZZ-GER-2022-04', 'ZZACT'),
  ('USD', 'EUR', 2022, 5, 'Closing', 1.0, 'ZZ-GER-2022-05', 'ZZACT'),
  ('USD', 'EUR', 2022, 5, 'Average', 1.0, 'ZZ-GER-2022-05', 'ZZACT'),
  ('USD', 'EUR', 2022, 6, 'Closing', 1.0, 'ZZ-GER-2022-06', 'ZZACT'),
  ('USD', 'EUR', 2022, 6, 'Average', 1.0, 'ZZ-GER-2022-06', 'ZZACT'),
  ('USD', 'EUR', 2022, 7, 'Closing', 1.0, 'ZZ-GER-2022-07', 'ZZACT'),
  ('USD', 'EUR', 2022, 7, 'Average', 1.0, 'ZZ-GER-2022-07', 'ZZACT'),
  ('USD', 'EUR', 2022, 8, 'Closing', 1.0, 'ZZ-GER-2022-08', 'ZZACT'),
  ('USD', 'EUR', 2022, 8, 'Average', 1.0, 'ZZ-GER-2022-08', 'ZZACT'),
  ('USD', 'EUR', 2022, 9, 'Closing', 1.0, 'ZZ-GER-2022-09', 'ZZACT'),
  ('USD', 'EUR', 2022, 9, 'Average', 1.0, 'ZZ-GER-2022-09', 'ZZACT'),
  ('USD', 'EUR', 2022, 10, 'Closing', 1.0, 'ZZ-GER-2022-10', 'ZZACT'),
  ('USD', 'EUR', 2022, 10, 'Average', 1.0, 'ZZ-GER-2022-10', 'ZZACT'),
  ('USD', 'EUR', 2022, 11, 'Closing', 1.0, 'ZZ-GER-2022-11', 'ZZACT'),
  ('USD', 'EUR', 2022, 11, 'Average', 1.0, 'ZZ-GER-2022-11', 'ZZACT'),
  ('USD', 'EUR', 2022, 12, 'Closing', 1.0, 'ZZ-GER-2022-12', 'ZZACT'),
  ('USD', 'EUR', 2022, 12, 'Average', 1.0, 'ZZ-GER-2022-12', 'ZZACT'),
  ('USD', 'EUR', 2023, 1, 'Closing', 1.0, 'ZZ-GER-2023-01', 'ZZACT'),
  ('USD', 'EUR', 2023, 1, 'Average', 1.0, 'ZZ-GER-2023-01', 'ZZACT'),
  ('USD', 'EUR', 2023, 2, 'Closing', 1.0, 'ZZ-GER-2023-02', 'ZZACT'),
  ('USD', 'EUR', 2023, 2, 'Average', 1.0, 'ZZ-GER-2023-02', 'ZZACT'),
  ('USD', 'EUR', 2023, 3, 'Closing', 1.0, 'ZZ-GER-2023-03', 'ZZACT'),
  ('USD', 'EUR', 2023, 3, 'Average', 1.0, 'ZZ-GER-2023-03', 'ZZACT'),
  ('USD', 'EUR', 2023, 4, 'Closing', 1.0, 'ZZ-GER-2023-04', 'ZZACT'),
  ('USD', 'EUR', 2023, 4, 'Average', 1.0, 'ZZ-GER-2023-04', 'ZZACT'),
  ('USD', 'EUR', 2023, 5, 'Closing', 1.0, 'ZZ-GER-2023-05', 'ZZACT'),
  ('USD', 'EUR', 2023, 5, 'Average', 1.0, 'ZZ-GER-2023-05', 'ZZACT'),
  ('USD', 'EUR', 2023, 6, 'Closing', 1.0, 'ZZ-GER-2023-06', 'ZZACT'),
  ('USD', 'EUR', 2023, 6, 'Average', 1.0, 'ZZ-GER-2023-06', 'ZZACT'),
  ('USD', 'EUR', 2023, 7, 'Closing', 1.0, 'ZZ-GER-2023-07', 'ZZACT'),
  ('USD', 'EUR', 2023, 7, 'Average', 1.0, 'ZZ-GER-2023-07', 'ZZACT'),
  ('USD', 'EUR', 2023, 8, 'Closing', 1.0, 'ZZ-GER-2023-08', 'ZZACT'),
  ('USD', 'EUR', 2023, 8, 'Average', 1.0, 'ZZ-GER-2023-08', 'ZZACT'),
  ('USD', 'EUR', 2023, 9, 'Closing', 1.0, 'ZZ-GER-2023-09', 'ZZACT'),
  ('USD', 'EUR', 2023, 9, 'Average', 1.0, 'ZZ-GER-2023-09', 'ZZACT'),
  ('USD', 'EUR', 2023, 10, 'Closing', 1.0, 'ZZ-GER-2023-10', 'ZZACT'),
  ('USD', 'EUR', 2023, 10, 'Average', 1.0, 'ZZ-GER-2023-10', 'ZZACT'),
  ('USD', 'EUR', 2023, 11, 'Closing', 1.0, 'ZZ-GER-2023-11', 'ZZACT'),
  ('USD', 'EUR', 2023, 11, 'Average', 1.0, 'ZZ-GER-2023-11', 'ZZACT'),
  ('USD', 'EUR', 2023, 12, 'Closing', 1.0, 'ZZ-GER-2023-12', 'ZZACT'),
  ('USD', 'EUR', 2023, 12, 'Average', 1.0, 'ZZ-GER-2023-12', 'ZZACT'),
  ('USD', 'EUR', 2024, 1, 'Closing', 1.0, 'ZZ-GER-2024-01', 'ZZACT'),
  ('USD', 'EUR', 2024, 1, 'Average', 1.0, 'ZZ-GER-2024-01', 'ZZACT'),
  ('USD', 'EUR', 2024, 2, 'Closing', 1.0, 'ZZ-GER-2024-02', 'ZZACT'),
  ('USD', 'EUR', 2024, 2, 'Average', 1.0, 'ZZ-GER-2024-02', 'ZZACT'),
  ('USD', 'EUR', 2024, 3, 'Closing', 1.0, 'ZZ-GER-2024-03', 'ZZACT'),
  ('USD', 'EUR', 2024, 3, 'Average', 1.0, 'ZZ-GER-2024-03', 'ZZACT');
INSERT INTO epm_gold.gold_trial_balance_by_partner
  (data_area_id, fiscal_year, fiscal_period, main_account, account_name, account_type_name, is_balance_sheet, is_pnl, partner_data_area_id, period_debit, period_credit, period_net_amount, transaction_count)
VALUES
  ('ZZRS', 2022, 1, 'ZZ1100', 'ZZ receivables', 'Asset', 1, 0, '', 1000, 0, 1000, 1),
  ('ZZRS', 2022, 1, 'ZZ2100', 'ZZ payables', 'Liability', 1, 0, '', 0, 200, -200, 1),
  ('ZZRS', 2022, 1, 'ZZ3000', 'ZZ share capital', 'Equity', 1, 0, '', 0, 800, -800, 1),
  ('ZZRS', 2024, 3, 'ZZ1100', 'ZZ receivables', 'Asset', 1, 0, '', 100, 0, 100, 1),
  ('ZZRS', 2024, 3, 'ZZ4000', 'ZZ revenue', 'Revenue', 0, 1, '', 0, 100, -100, 1);
INSERT INTO epm_gold.gold_trial_balance
  (data_area_id, fiscal_year, fiscal_period, main_account, account_name, account_type_name, is_balance_sheet, is_pnl, period_debit, period_credit, period_net_amount, transaction_count)
VALUES
  ('ZZRS', 2022, 1, 'ZZ1100', 'ZZ receivables', 'Asset', 1, 0, 1000, 0, 1000, 1),
  ('ZZRS', 2022, 1, 'ZZ2100', 'ZZ payables', 'Liability', 1, 0, 0, 200, -200, 1),
  ('ZZRS', 2022, 1, 'ZZ3000', 'ZZ share capital', 'Equity', 1, 0, 0, 800, -800, 1),
  ('ZZRS', 2024, 3, 'ZZ1100', 'ZZ receivables', 'Asset', 1, 0, 100, 0, 100, 1),
  ('ZZRS', 2024, 3, 'ZZ4000', 'ZZ revenue', 'Revenue', 0, 1, 0, 100, -100, 1);
INSERT INTO epm_staging.business_combinations
  (name, consolidation_group, acquired_entity, acquisition_date, share_acquired_pct, consideration_currency, total_consideration, net_assets_acquired, fair_value_adjustments, goodwill, bargain_purchase_gain, nci_at_acquisition, ownership_period, nci_measurement)
VALUES
  ('BC-ZZRG-ZZRS-2022-01-01', 'ZZRG', 'ZZRS', '2022-01-01', 70, 'USD', 700, 800, 0, 140, 0, 240, 'ZZ-OP-ZZRS', 'partial'),
  ('BC-ZZRG-ZZRS-2024-03-10', 'ZZRG', 'ZZRS', '2024-03-10', 70, 'USD', 700, 800, 0, 140, 0, 240, 'ZZ-OP-ZZRS', 'partial');
INSERT INTO epm_staging.business_combination_consideration
  (parent, idx, component, amount, currency, settlement_date, description)
VALUES
  ('BC-ZZRG-ZZRS-2022-01-01', 1, 'Cash', 700, 'USD', '2022-01-01', 'Cash paid at completion'),
  ('BC-ZZRG-ZZRS-2024-03-10', 1, 'Cash', 700, 'USD', '2024-03-10', 'Cash paid at completion');
INSERT INTO epm_staging.business_combination_acquired_balances
  (parent, idx, main_account, book_amount, fair_value_adjustment, note)
VALUES
  ('BC-ZZRG-ZZRS-2022-01-01', 1, 'ZZ1100', 1000, 0, 'ZZ receivables'),
  ('BC-ZZRG-ZZRS-2022-01-01', 2, 'ZZ2100', -200, 0, 'ZZ payables'),
  ('BC-ZZRG-ZZRS-2022-01-01', 3, 'ZZ3000', -800, 0, 'ZZ share capital'),
  ('BC-ZZRG-ZZRS-2024-03-10', 1, 'ZZ1100', 1000, 0, 'ZZ receivables'),
  ('BC-ZZRG-ZZRS-2024-03-10', 2, 'ZZ2100', -200, 0, 'ZZ payables'),
  ('BC-ZZRG-ZZRS-2024-03-10', 3, 'ZZ3000', -800, 0, 'ZZ share capital');
INSERT INTO epm_staging.business_disposals
  (name, consolidation_group, disposed_entity, disposal_date, share_disposed_pct, retained_interest_pct, proceeds_currency, total_proceeds, ownership_period)
VALUES
  ('BD-ZZRG-ZZRS-2024-03-10', 'ZZRG', 'ZZRS', '2024-03-10', 70, 0, 'USD', 800, 'ZZ-OP-ZZRS');
INSERT INTO epm_staging.business_disposal_proceeds
  (parent, idx, component, amount, currency, settlement_date, description)
VALUES
  ('BD-ZZRG-ZZRS-2024-03-10', 1, 'Cash', 800, 'USD', '2024-03-10', 'Cash received at completion');
