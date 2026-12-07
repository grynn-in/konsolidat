-- gate: build gold_ownership_exits gold_entity_ownership gold_consolidated_trial_balance gold_acquisition_adjustments gold_business_combination_journal gold_business_disposal_journal gold_consolidation_adjustments gold_equity_method_associates gold_fx_revaluation gold_goodwill_amortisation_journal gold_ic_reconciliation gold_ic_eliminations gold_nci_attribution_journal gold_ownership_exit_journal gold_ic_side_slices gold_fully_consolidated_tb assert_exit_journal_pnl_matches_treatment assert_post_exit_pnl_carries_its_slices
-- gate: expect assert_exit_journal_pnl_matches_treatment pass
-- gate: expect assert_post_exit_pnl_carries_its_slices pass
-- konsolidat#310 K2.4 re-review, finding 2: an ancestor's retained-equity disposal on a path the descendant has already
-- left does not cut the descendant's exit. Fixture E3 (assert_disposal_hand_table.retained_equity_with_descendants_pro_rate)
-- as ZZKA holding ZZKB under 'Pro-rate by days', with ZZKB moved on 2026-01-31 from ZZKA to ZZKX (in the group, 100%
-- 'full', a second consolidation_ancestry path ZZKH/ZZKX/ZZKB). ZZKA's 70% is sold on 2026-02-15 (30% kept at 'equity'
-- from 16 Feb). ZZKB's link under ZZKX ends on 2026-02-10 with no successor: a plain exit, P = P2, F = P3.
-- The path through ZZKA is dead at 15 Feb (ZZKB's link under ZZKA ended on 31 Jan), so ZZKA's disposal is not a cut for
-- ZZKB: the cut is 10 Feb. Days after the cut: dateDiff('day', 10 Feb, 28 Feb) = 18 of 28.
-- Hand figure (USD), pinned in tests/assert_exit_journal_pnl_matches_treatment.sql under var fixture_tests:
--   EXIT_ZZKH_ZZKB line 106 ZZ4000 = +40 x 18/28 = +25.714286 (ZZKB's February revenue of 40 after the cut).
-- Red on the finding 1 fix: the dead path's 15 Feb end counts, cut = max(15 Feb, 10 Feb) = 15 Feb, line 106 +18.571429.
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
ALTER TABLE epm_gold.consolidation_groups ADD COLUMN IF NOT EXISTS retained_interest_account String DEFAULT '';
ALTER TABLE epm_staging.consolidation_ancestry ADD COLUMN IF NOT EXISTS path_id String, ADD COLUMN IF NOT EXISTS link_owner_group String, ADD COLUMN IF NOT EXISTS link_owner_data_area_id String;
ALTER TABLE epm_staging.ownership_periods ADD COLUMN IF NOT EXISTS owner_group String, ADD COLUMN IF NOT EXISTS owner_data_area_id String, MODIFY ORDER BY (consolidation_group, data_area_id, effective_date, owner_group, owner_data_area_id);
CREATE TABLE IF NOT EXISTS epm_staging.consolidation_method_declarations (consolidation_group String, data_area_id String, consolidation_method String, effective_date Date, end_date Date DEFAULT '9999-12-31', reason String, updated_at DateTime DEFAULT now()) ENGINE = ReplacingMergeTree(updated_at) ORDER BY (consolidation_group, data_area_id, effective_date);
CREATE TABLE IF NOT EXISTS epm_staging.business_combinations (name String, consolidation_group String, acquired_entity String, acquisition_date Date, share_acquired_pct Float64, consideration_currency String, total_consideration Float64, net_assets_acquired Float64, fair_value_adjustments Float64, goodwill Float64, bargain_purchase_gain Float64, nci_at_acquisition Float64, ownership_period String) ENGINE = MergeTree ORDER BY name;
ALTER TABLE epm_staging.business_combinations ADD COLUMN IF NOT EXISTS nci_measurement String DEFAULT '';
ALTER TABLE epm_staging.business_combinations ADD COLUMN IF NOT EXISTS nci_fair_value Float64 DEFAULT 0;
CREATE TABLE IF NOT EXISTS epm_staging.business_combination_consideration (parent String, idx UInt16, component String, amount Float64, currency String, settlement_date Date, description String) ENGINE = MergeTree ORDER BY (parent, idx);
CREATE TABLE IF NOT EXISTS epm_staging.business_combination_acquired_balances (parent String, idx UInt16, main_account String, book_amount Float64, fair_value_adjustment Float64, note String) ENGINE = MergeTree ORDER BY (parent, idx);
CREATE TABLE IF NOT EXISTS epm_staging.business_combination_costs (parent String, idx UInt16, kind String, amount Float64, currency String, description String) ENGINE = MergeTree ORDER BY (parent, idx);
CREATE TABLE IF NOT EXISTS epm_staging.business_disposals (name String, consolidation_group String, disposed_entity String, disposal_date Date, share_disposed_pct Float64, retained_interest_pct Float64, proceeds_currency String, total_proceeds Float64, ownership_period String, retained_interest_fair_value Float64 DEFAULT 0, retained_interest_currency String DEFAULT '', retained_interest_method String DEFAULT '', retained_ownership_period String DEFAULT '') ENGINE = MergeTree ORDER BY name;
CREATE TABLE IF NOT EXISTS epm_staging.business_disposal_proceeds (parent String, idx UInt16, component String, amount Float64, currency String, settlement_date Date, description String) ENGINE = MergeTree ORDER BY (parent, idx);
ALTER TABLE epm_gold.gold_trial_balance_by_partner ADD COLUMN IF NOT EXISTS is_year_end_close UInt8 DEFAULT 0;
INSERT INTO epm_staging.consolidation_ancestry
  (consolidation_group, data_area_id, link_group, link_data_area_id, link_depth, depth, path, path_id, link_owner_group, link_owner_data_area_id)
VALUES
  ('ZZKH', 'ZZKA', 'ZZKH', 'ZZKA', 1, 1, 'ZZKH/ZZKA', 'ZZKH/ZZKA', 'ZZKH', ''),
  ('ZZKH', 'ZZKB', 'ZZKH', 'ZZKA', 1, 2, 'ZZKH/ZZKA/ZZKB', 'ZZKH/ZZKA/ZZKB', 'ZZKH', ''),
  ('ZZKH', 'ZZKB', 'ZZKH', 'ZZKB', 2, 2, 'ZZKH/ZZKA/ZZKB', 'ZZKH/ZZKA/ZZKB', 'ZZKH', 'ZZKA'),
  ('ZZKH', 'ZZKX', 'ZZKH', 'ZZKX', 1, 1, 'ZZKH/ZZKX', 'ZZKH/ZZKX', 'ZZKH', ''),
  ('ZZKH', 'ZZKB', 'ZZKH', 'ZZKX', 1, 2, 'ZZKH/ZZKX/ZZKB', 'ZZKH/ZZKX/ZZKB', 'ZZKH', ''),
  ('ZZKH', 'ZZKB', 'ZZKH', 'ZZKB', 2, 2, 'ZZKH/ZZKX/ZZKB', 'ZZKH/ZZKX/ZZKB', 'ZZKH', 'ZZKX');
INSERT INTO epm_staging.consolidation_hierarchy
  (consolidation_group, data_area_id, parent_group, hierarchy_level, path)
VALUES
  ('ZZKH', 'ZZKA', '', 1, 'ZZKH'),
  ('ZZKH', 'ZZKX', '', 1, 'ZZKH'),
  ('ZZKH', 'ZZKB', '', 2, 'ZZKH/ZZKX');
INSERT INTO epm_staging.ownership_periods
  (consolidation_group, data_area_id, effective_date, end_date, ownership_pct, consolidation_method, owner_group, owner_data_area_id, is_disposal, disposal_date)
VALUES
  ('ZZKH', 'ZZKA', '2026-01-01', '2026-02-15', 100, 'full', 'ZZKH', '', 1, '2026-02-15'),
  ('ZZKH', 'ZZKA', '2026-02-16', '2149-06-06', 30, 'equity', 'ZZKH', '', 0, '9999-12-31'),
  ('ZZKH', 'ZZKB', '2026-01-01', '2026-01-31', 100, 'full', 'ZZKH', 'ZZKA', 0, '9999-12-31'),
  ('ZZKH', 'ZZKB', '2026-02-01', '2026-02-10', 100, 'full', 'ZZKH', 'ZZKX', 0, '9999-12-31'),
  ('ZZKH', 'ZZKX', '2020-01-01', '2149-06-06', 100, 'full', 'ZZKH', '', 0, '9999-12-31');
INSERT INTO epm_staging.entities
  (data_area_id, entity_name, parent_entity, is_group, status, accounting_currency, country, erp_source)
VALUES
  ('ZZKA', 'ZZ Disposed Subsidiary', 'ZZKH', 0, 'Active', 'EUR', 'DE', ''),
  ('ZZKB', 'ZZ Held Descendant', 'ZZKX', 0, 'Active', 'USD', 'US', ''),
  ('ZZKX', 'ZZ Other Holding', 'ZZKH', 0, 'Active', 'USD', 'US', '');
INSERT INTO epm_silver.silver_entity_currencies
  (data_area_id, accounting_currency)
VALUES
  ('ZZKA', 'EUR'),
  ('ZZKB', 'USD'),
  ('ZZKX', 'USD');
INSERT INTO epm_silver.silver_main_accounts
  (main_account_id, account_name, account_type, account_type_name, is_pnl, is_balance_sheet, is_equity, fx_method, is_posting, is_retained_earnings, uses_historical_rate)
VALUES
  ('ZZ1000', 'ZZ cash', 'Asset', 'Asset', 0, 1, 0, 'closing', 1, 0, 0),
  ('ZZ1100', 'ZZ receivables', 'Asset', 'Asset', 0, 1, 0, 'closing', 1, 0, 0),
  ('ZZ1800', 'ZZ goodwill', 'Asset', 'Asset', 0, 1, 0, 'closing', 1, 0, 0),
  ('ZZ1900', 'ZZ fair value adjustments', 'Asset', 'Asset', 0, 1, 0, 'closing', 1, 0, 0),
  ('ZZ2100', 'ZZ payables', 'Liability', 'Liability', 0, 1, 0, 'closing', 1, 0, 0),
  ('ZZ3000', 'ZZ share capital', 'Equity', 'Equity', 0, 1, 1, 'closing', 1, 0, 0),
  ('ZZ3100', 'ZZ retained earnings', 'Equity', 'Equity', 0, 1, 1, 'closing', 1, 1, 0),
  ('ZZ3400', 'ZZ non-controlling interest', 'Equity', 'Equity', 0, 1, 1, 'closing', 1, 0, 0),
  ('ZZ3500', 'ZZ investment in subsidiaries', 'Asset', 'Asset', 0, 1, 0, 'closing', 1, 0, 0),
  ('ZZ3600', 'ZZ retained interest in former subsidiaries', 'Asset', 'Asset', 0, 1, 0, 'closing', 1, 0, 0),
  ('ZZ4000', 'ZZ revenue', 'Revenue', 'Revenue', 1, 0, 0, 'average', 1, 0, 0),
  ('ZZ4950', 'ZZ gain or loss on disposal', 'Revenue', 'Revenue', 1, 0, 0, 'average', 1, 0, 0),
  ('ZZ4960', 'ZZ gain or loss on ownership exit', 'Revenue', 'Revenue', 1, 0, 0, 'average', 1, 0, 0);
INSERT INTO epm_gold.consolidation_groups
  (consolidation_group, data_area_id, entity_name, reporting_currency,
   nci_measurement, accounting_framework, goodwill_treatment, acquisition_costs_treatment, measurement_period, bargain_purchase,
   goodwill_account, fair_value_adjustment_account, investment_account, nci_account, bargain_purchase_gain_account,
   disposal_gain_loss_account, disposal_proceeds_account, partial_period_treatment, exit_gain_loss_account, retained_interest_account)
VALUES
  ('ZZKH', '', 'ZZ Disposal Group', 'USD',
   'partial', 'IFRS', 'Impairment only', 'Expense', 'Off', 'Recognise gain',
   'ZZ1800', 'ZZ1900', 'ZZ3500', 'ZZ3400', '',
   'ZZ4950', 'ZZ1000', 'Pro-rate by days', 'ZZ4960', 'ZZ3600'),
  ('ZZKH', 'ZZKA', 'ZZ Disposed Subsidiary', 'USD',
   '', '', '', '', '', '',
   '', '', '', '', '',
   '', '', '', '', ''),
  ('ZZKH', 'ZZKB', 'ZZ Held Descendant', 'USD',
   '', '', '', '', '', '',
   '', '', '', '', '',
   '', '', '', '', ''),
  ('ZZKH', 'ZZKX', 'ZZ Other Holding', 'USD',
   '', '', '', '', '', '',
   '', '', '', '', '',
   '', '', '', '', '');
INSERT INTO epm_staging.fiscal_periods
  (fiscal_year, fiscal_period, period_code, period_label, period_type, start_date, end_date, quarter, status)
VALUES
  (2026, 1, 'FY2026-P01', 'Jan 2026', 'Regular', '2026-01-01', '2026-01-31', 'Q1', 'Open'),
  (2026, 2, 'FY2026-P02', 'Feb 2026', 'Regular', '2026-02-01', '2026-02-28', 'Q1', 'Open'),
  (2026, 3, 'FY2026-P03', 'Mar 2026', 'Regular', '2026-03-01', '2026-03-31', 'Q1', 'Open');
INSERT INTO epm_gold.currencies
  (currency_code, currency_name, symbol, minor_unit, usd_log10)
VALUES
  ('USD', 'US Dollar', '$', 2, 0),
  ('EUR', 'Euro', 'E', 2, 0);
INSERT INTO epm_staging.rate_sets
  (rate_set, label, is_actuals)
VALUES
  ('ZZACT', 'ZZ actuals', 1);
ALTER TABLE epm_staging.group_exchange_rates ADD COLUMN IF NOT EXISTS rate_set String;
INSERT INTO epm_staging.group_exchange_rates
  (to_currency, from_currency, fiscal_year, fiscal_period, rate_type, rate, document, rate_set)
VALUES
  ('USD', 'EUR', 2026, 1, 'Closing', 1.20, 'ZZ-GER-2026-01', 'ZZACT'),
  ('USD', 'EUR', 2026, 1, 'Average', 1.20, 'ZZ-GER-2026-01', 'ZZACT'),
  ('USD', 'EUR', 2026, 2, 'Closing', 1.25, 'ZZ-GER-2026-02', 'ZZACT'),
  ('USD', 'EUR', 2026, 2, 'Average', 1.00, 'ZZ-GER-2026-02', 'ZZACT'),
  ('USD', 'EUR', 2026, 3, 'Closing', 1.25, 'ZZ-GER-2026-03', 'ZZACT'),
  ('USD', 'EUR', 2026, 3, 'Average', 1.25, 'ZZ-GER-2026-03', 'ZZACT');
INSERT INTO epm_gold.gold_trial_balance_by_partner
  (data_area_id, fiscal_year, fiscal_period, main_account, account_name, account_type_name, is_balance_sheet, is_pnl, partner_data_area_id, period_debit, period_credit, period_net_amount, transaction_count)
VALUES
  ('ZZKA', 2026, 1, 'ZZ1100', 'ZZ receivables', 'Asset', 1, 0, '', 950, 0, 950, 1),
  ('ZZKA', 2026, 1, 'ZZ2100', 'ZZ payables', 'Liability', 1, 0, '', 0, 200, -200, 1),
  ('ZZKA', 2026, 1, 'ZZ3000', 'ZZ share capital', 'Equity', 1, 0, '', 0, 100, -100, 1),
  ('ZZKA', 2026, 1, 'ZZ3100', 'ZZ retained earnings', 'Equity', 1, 0, '', 0, 650, -650, 1),
  ('ZZKA', 2026, 2, 'ZZ1100', 'ZZ receivables', 'Asset', 1, 0, '', 50, 0, 50, 1),
  ('ZZKA', 2026, 2, 'ZZ4000', 'ZZ revenue', 'Revenue', 0, 1, '', 0, 50, -50, 1),
  ('ZZKA', 2026, 3, 'ZZ1100', 'ZZ receivables', 'Asset', 1, 0, '', 80, 0, 80, 1),
  ('ZZKA', 2026, 3, 'ZZ4000', 'ZZ revenue', 'Revenue', 0, 1, '', 0, 80, -80, 1),
  ('ZZKB', 2026, 1, 'ZZ1100', 'ZZ receivables', 'Asset', 1, 0, '', 200, 0, 200, 1),
  ('ZZKB', 2026, 1, 'ZZ3000', 'ZZ share capital', 'Equity', 1, 0, '', 0, 200, -200, 1),
  ('ZZKB', 2026, 2, 'ZZ1100', 'ZZ receivables', 'Asset', 1, 0, '', 40, 0, 40, 1),
  ('ZZKB', 2026, 2, 'ZZ4000', 'ZZ revenue', 'Revenue', 0, 1, '', 0, 40, -40, 1);
INSERT INTO epm_gold.gold_trial_balance
  (data_area_id, fiscal_year, fiscal_period, main_account, account_name, account_type_name, is_balance_sheet, is_pnl, period_debit, period_credit, period_net_amount, transaction_count)
VALUES
  ('ZZKA', 2026, 1, 'ZZ1100', 'ZZ receivables', 'Asset', 1, 0, 950, 0, 950, 1),
  ('ZZKA', 2026, 1, 'ZZ2100', 'ZZ payables', 'Liability', 1, 0, 0, 200, -200, 1),
  ('ZZKA', 2026, 1, 'ZZ3000', 'ZZ share capital', 'Equity', 1, 0, 0, 100, -100, 1),
  ('ZZKA', 2026, 1, 'ZZ3100', 'ZZ retained earnings', 'Equity', 1, 0, 0, 650, -650, 1),
  ('ZZKA', 2026, 2, 'ZZ1100', 'ZZ receivables', 'Asset', 1, 0, 50, 0, 50, 1),
  ('ZZKA', 2026, 2, 'ZZ4000', 'ZZ revenue', 'Revenue', 0, 1, 0, 50, -50, 1),
  ('ZZKA', 2026, 3, 'ZZ1100', 'ZZ receivables', 'Asset', 1, 0, 80, 0, 80, 1),
  ('ZZKA', 2026, 3, 'ZZ4000', 'ZZ revenue', 'Revenue', 0, 1, 0, 80, -80, 1),
  ('ZZKB', 2026, 1, 'ZZ1100', 'ZZ receivables', 'Asset', 1, 0, 200, 0, 200, 1),
  ('ZZKB', 2026, 1, 'ZZ3000', 'ZZ share capital', 'Equity', 1, 0, 0, 200, -200, 1),
  ('ZZKB', 2026, 2, 'ZZ1100', 'ZZ receivables', 'Asset', 1, 0, 40, 0, 40, 1),
  ('ZZKB', 2026, 2, 'ZZ4000', 'ZZ revenue', 'Revenue', 0, 1, 0, 40, -40, 1);
INSERT INTO epm_staging.business_combinations
  (name, consolidation_group, acquired_entity, acquisition_date, share_acquired_pct, consideration_currency, total_consideration, net_assets_acquired, fair_value_adjustments, goodwill, bargain_purchase_gain, nci_at_acquisition, ownership_period, nci_measurement)
VALUES
  ('BC-ZZKH-ZZKA-2026-01-01', 'ZZKH', 'ZZKA', '2026-01-01', 100, 'USD', 900, 900, 0, 0, 0, 0, 'ZZ-OP-ZZKA-1', 'partial');
INSERT INTO epm_staging.business_combination_consideration
  (parent, idx, component, amount, currency, settlement_date, description)
VALUES
  ('BC-ZZKH-ZZKA-2026-01-01', 1, 'Cash', 900, 'USD', '2026-01-01', 'Cash paid at completion');
INSERT INTO epm_staging.business_combination_acquired_balances
  (parent, idx, main_account, book_amount, fair_value_adjustment, note)
VALUES
  ('BC-ZZKH-ZZKA-2026-01-01', 1, 'ZZ1100', 950, 0, 'Receivables'),
  ('BC-ZZKH-ZZKA-2026-01-01', 2, 'ZZ2100', -200, 0, 'Payables'),
  ('BC-ZZKH-ZZKA-2026-01-01', 3, 'ZZ3000', -100, 0, 'Share capital'),
  ('BC-ZZKH-ZZKA-2026-01-01', 4, 'ZZ3100', -650, 0, 'Retained earnings at acquisition');
INSERT INTO epm_staging.business_disposals
  (name, consolidation_group, disposed_entity, disposal_date, share_disposed_pct, retained_interest_pct, proceeds_currency, total_proceeds, ownership_period, retained_interest_method, retained_interest_fair_value, retained_interest_currency, retained_ownership_period)
VALUES
  ('BD-ZZKH-ZZKA-2026-02-15', 'ZZKH', 'ZZKA', '2026-02-15', 70, 30, 'USD', 840, 'ZZ-OP-ZZKA-1', 'equity', 420, 'USD', 'ZZ-OP-ZZKA-2');
INSERT INTO epm_staging.business_disposal_proceeds
  (parent, idx, component, amount, currency, settlement_date, description)
VALUES
  ('BD-ZZKH-ZZKA-2026-02-15', 1, 'Cash', 840, 'USD', '2026-02-15', 'Cash received at completion');

