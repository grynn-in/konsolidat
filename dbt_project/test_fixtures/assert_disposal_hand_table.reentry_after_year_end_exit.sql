-- gate: build gold_ownership_exits gold_entity_ownership gold_consolidated_trial_balance gold_acquisition_adjustments gold_business_combination_journal gold_fx_revaluation gold_goodwill_amortisation_journal gold_nci_attribution_journal gold_business_disposal_journal assert_disposal_hand_table assert_disposal_journal_balances assert_cta_recycled_on_disposal
-- gate: expect assert_disposal_hand_table pass
-- gate: expect assert_disposal_journal_balances pass
-- gate: expect assert_cta_recycled_on_disposal pass
-- Named so it exists (empty): epm_gold.gold_ownership_exit_journal, which assert_disposal_hand_table reads for the
-- K2.4 exits of a retained associate (konsolidat#310).
-- Named so it exists (empty): epm_gold.gold_fully_consolidated_tb, which assert_disposal_hand_table reads for
-- .retained_equity's period after the sale (konsolidat#310 K2.3 review round 2, finding 5).
-- konsolidat#310 Q3 B, PR #424 re-review finding 1: the disposal window starts after the previous exit's PERIOD P,
-- not at its first period out F. A link that ends on the last day of a year is held through Closing P13,
-- Adjustment P14 and the next year's Opening P0 (macro ownership_exits, 'Year end'), so P = FY2025 P12 and
-- F = FY2026 P1. The exit journal reverses through P only; a layer-1 row of E in P14 stays carried, and the next
-- derecognition reverses it (gold_ownership_exit_journal bounds a later exit from P + 1 for that reason).
-- Group ZZRG (USD), entity ZZRY (EUR at a flat 1.00, so no CTA), 100% full.
--   Holding 1: 2025-11-01 to 2025-12-31 (BC1, net assets 800, no goodwill); a bare end, no Business Disposal.
--   FY2025 P14: an audit adjustment, ZZ1100 +50 / ZZ2100 -50, while E is still held.
--   Holding 2: 2026-02-01 to 2026-03-31 (BC2, net assets 800); FY2026 P2 ZZ1100 +100 / ZZ2100 -100;
--   BD on 2026-03-31 (FY2026 P3) for 900 USD.
-- Hand computation (USD): holding 2's layer 1 is the cumulative balance, ZZ1100 1,150 | ZZ2100 -350, and the P14
-- row from holding 1 is still carried, ZZ1100 50 | ZZ2100 -50. The disposal reverses both:
--   line 0 ZZ1100 -1,200 | ZZ2100 +400; 111 ZZ1000 +900; 199 ZZ4950 -100.
-- Bounded from F (before the fix): line 0 ZZ1100 -1,150 | ZZ2100 +350, and the P14 row stays on the balance sheet.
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
  ('ZZRG', 'ZZRY', 'ZZRG', 'ZZRY', 1, 1, 'ZZRG/ZZRY', 'ZZRG/ZZRY', 'ZZRG', '');
INSERT INTO epm_staging.consolidation_hierarchy
  (consolidation_group, data_area_id, parent_group, hierarchy_level, path)
VALUES
  ('ZZRG', 'ZZRY', '', 1, 'ZZRG');
INSERT INTO epm_staging.ownership_periods
  (consolidation_group, data_area_id, effective_date, end_date, ownership_pct, consolidation_method, owner_group, owner_data_area_id, is_disposal, disposal_date)
VALUES
  ('ZZRG', 'ZZRY', '2025-11-01', '2025-12-31', 100, 'full', 'ZZRG', '', 0, '2149-06-06'),
  ('ZZRG', 'ZZRY', '2026-02-01', '2026-03-31', 100, 'full', 'ZZRG', '', 1, '2026-03-31');
INSERT INTO epm_staging.entities
  (data_area_id, entity_name, parent_entity, is_group, status, accounting_currency, country, erp_source)
VALUES
  ('ZZRY', 'ZZ Disposed Subsidiary', 'ZZRG', 0, 'Active', 'EUR', 'DE', '');
INSERT INTO epm_silver.silver_entity_currencies
  (data_area_id, accounting_currency)
VALUES
  ('ZZRY', 'EUR');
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
  ('ZZRG', 'ZZRY', 'ZZ Disposed Subsidiary', 'USD', '', '', '', '', '', '', '', '', '', '', '', '', '', '', '', '', 0);
INSERT INTO epm_gold.currencies
  (currency_code, currency_name, symbol, minor_unit, usd_log10)
VALUES
  ('USD', 'US Dollar', '$', 2, 0),
  ('EUR', 'Euro', 'E', 2, 0);
INSERT INTO epm_staging.fiscal_periods
  (fiscal_year, fiscal_period, period_code, period_label, period_type, start_date, end_date, quarter, status)
VALUES
  (2025, 11, 'FY2025-P11', 'Nov 2025', 'Regular', '2025-11-01', '2025-11-30', 'Q4', 'Open'),
  (2025, 12, 'FY2025-P12', 'Dec 2025', 'Regular', '2025-12-01', '2025-12-31', 'Q4', 'Open'),
  (2025, 13, 'FY2025-P13', 'FY2025 closing', 'Closing', '2025-12-31', '2025-12-31', 'Q4', 'Open'),
  (2025, 14, 'FY2025-P14', 'FY2025 adjustment', 'Adjustment', '2025-12-31', '2025-12-31', '', 'Open'),
  (2026, 0, 'FY2026-P00', 'FY2026 opening', 'Opening', '2026-01-01', '2026-01-01', '', 'Open'),
  (2026, 1, 'FY2026-P01', 'Jan 2026', 'Regular', '2026-01-01', '2026-01-31', 'Q1', 'Open'),
  (2026, 2, 'FY2026-P02', 'Feb 2026', 'Regular', '2026-02-01', '2026-02-28', 'Q1', 'Open'),
  (2026, 3, 'FY2026-P03', 'Mar 2026', 'Regular', '2026-03-01', '2026-03-31', 'Q1', 'Open');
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
  ('USD', 'EUR', 2025, 11, 'Closing', 1.0, 'ZZ-GER-2025-11', 'ZZACT'),
  ('USD', 'EUR', 2025, 11, 'Average', 1.0, 'ZZ-GER-2025-11', 'ZZACT'),
  ('USD', 'EUR', 2025, 12, 'Closing', 1.0, 'ZZ-GER-2025-12', 'ZZACT'),
  ('USD', 'EUR', 2025, 12, 'Average', 1.0, 'ZZ-GER-2025-12', 'ZZACT'),
  ('USD', 'EUR', 2025, 13, 'Closing', 1.0, 'ZZ-GER-2025-13', 'ZZACT'),
  ('USD', 'EUR', 2025, 13, 'Average', 1.0, 'ZZ-GER-2025-13', 'ZZACT'),
  ('USD', 'EUR', 2025, 14, 'Closing', 1.0, 'ZZ-GER-2025-14', 'ZZACT'),
  ('USD', 'EUR', 2025, 14, 'Average', 1.0, 'ZZ-GER-2025-14', 'ZZACT'),
  ('USD', 'EUR', 2026, 0, 'Closing', 1.0, 'ZZ-GER-2026-00', 'ZZACT'),
  ('USD', 'EUR', 2026, 0, 'Average', 1.0, 'ZZ-GER-2026-00', 'ZZACT'),
  ('USD', 'EUR', 2026, 1, 'Closing', 1.0, 'ZZ-GER-2026-01', 'ZZACT'),
  ('USD', 'EUR', 2026, 1, 'Average', 1.0, 'ZZ-GER-2026-01', 'ZZACT'),
  ('USD', 'EUR', 2026, 2, 'Closing', 1.0, 'ZZ-GER-2026-02', 'ZZACT'),
  ('USD', 'EUR', 2026, 2, 'Average', 1.0, 'ZZ-GER-2026-02', 'ZZACT'),
  ('USD', 'EUR', 2026, 3, 'Closing', 1.0, 'ZZ-GER-2026-03', 'ZZACT'),
  ('USD', 'EUR', 2026, 3, 'Average', 1.0, 'ZZ-GER-2026-03', 'ZZACT');
INSERT INTO epm_gold.gold_trial_balance_by_partner
  (data_area_id, fiscal_year, fiscal_period, main_account, account_name, account_type_name, is_balance_sheet, is_pnl, partner_data_area_id, period_debit, period_credit, period_net_amount, transaction_count)
VALUES
  ('ZZRY', 2025, 11, 'ZZ1100', 'ZZ receivables', 'Asset', 1, 0, '', 1000, 0, 1000, 1),
  ('ZZRY', 2025, 11, 'ZZ2100', 'ZZ payables', 'Liability', 1, 0, '', 0, 200, -200, 1),
  ('ZZRY', 2025, 11, 'ZZ3000', 'ZZ share capital', 'Equity', 1, 0, '', 0, 800, -800, 1),
  ('ZZRY', 2025, 14, 'ZZ1100', 'ZZ receivables', 'Asset', 1, 0, '', 50, 0, 50, 1),
  ('ZZRY', 2025, 14, 'ZZ2100', 'ZZ payables', 'Liability', 1, 0, '', 0, 50, -50, 1),
  ('ZZRY', 2026, 2, 'ZZ1100', 'ZZ receivables', 'Asset', 1, 0, '', 100, 0, 100, 1),
  ('ZZRY', 2026, 2, 'ZZ2100', 'ZZ payables', 'Liability', 1, 0, '', 0, 100, -100, 1);
INSERT INTO epm_gold.gold_trial_balance
  (data_area_id, fiscal_year, fiscal_period, main_account, account_name, account_type_name, is_balance_sheet, is_pnl, period_debit, period_credit, period_net_amount, transaction_count)
VALUES
  ('ZZRY', 2025, 11, 'ZZ1100', 'ZZ receivables', 'Asset', 1, 0, 1000, 0, 1000, 1),
  ('ZZRY', 2025, 11, 'ZZ2100', 'ZZ payables', 'Liability', 1, 0, 0, 200, -200, 1),
  ('ZZRY', 2025, 11, 'ZZ3000', 'ZZ share capital', 'Equity', 1, 0, 0, 800, -800, 1),
  ('ZZRY', 2025, 14, 'ZZ1100', 'ZZ receivables', 'Asset', 1, 0, 50, 0, 50, 1),
  ('ZZRY', 2025, 14, 'ZZ2100', 'ZZ payables', 'Liability', 1, 0, 0, 50, -50, 1),
  ('ZZRY', 2026, 2, 'ZZ1100', 'ZZ receivables', 'Asset', 1, 0, 100, 0, 100, 1),
  ('ZZRY', 2026, 2, 'ZZ2100', 'ZZ payables', 'Liability', 1, 0, 0, 100, -100, 1);
INSERT INTO epm_staging.business_combinations
  (name, consolidation_group, acquired_entity, acquisition_date, share_acquired_pct, consideration_currency, total_consideration, net_assets_acquired, fair_value_adjustments, goodwill, bargain_purchase_gain, nci_at_acquisition, ownership_period, nci_measurement)
VALUES
  ('BC-ZZRG-ZZRY-2025-11-01', 'ZZRG', 'ZZRY', '2025-11-01', 100, 'USD', 800, 800, 0, 0, 0, 0, 'ZZ-OP-ZZRY', 'partial'),
  ('BC-ZZRG-ZZRY-2026-02-01', 'ZZRG', 'ZZRY', '2026-02-01', 100, 'USD', 800, 800, 0, 0, 0, 0, 'ZZ-OP-ZZRY', 'partial');
INSERT INTO epm_staging.business_combination_consideration
  (parent, idx, component, amount, currency, settlement_date, description)
VALUES
  ('BC-ZZRG-ZZRY-2025-11-01', 1, 'Cash', 800, 'USD', '2025-11-01', 'Cash paid at completion'),
  ('BC-ZZRG-ZZRY-2026-02-01', 1, 'Cash', 800, 'USD', '2026-02-01', 'Cash paid at completion');
INSERT INTO epm_staging.business_combination_acquired_balances
  (parent, idx, main_account, book_amount, fair_value_adjustment, note)
VALUES
  ('BC-ZZRG-ZZRY-2025-11-01', 1, 'ZZ1100', 1000, 0, 'ZZ receivables'),
  ('BC-ZZRG-ZZRY-2025-11-01', 2, 'ZZ2100', -200, 0, 'ZZ payables'),
  ('BC-ZZRG-ZZRY-2025-11-01', 3, 'ZZ3000', -800, 0, 'ZZ share capital'),
  ('BC-ZZRG-ZZRY-2026-02-01', 1, 'ZZ1100', 1050, 0, 'ZZ receivables'),
  ('BC-ZZRG-ZZRY-2026-02-01', 2, 'ZZ2100', -250, 0, 'ZZ payables'),
  ('BC-ZZRG-ZZRY-2026-02-01', 3, 'ZZ3000', -800, 0, 'ZZ share capital');
INSERT INTO epm_staging.business_disposals
  (name, consolidation_group, disposed_entity, disposal_date, share_disposed_pct, retained_interest_pct, proceeds_currency, total_proceeds, ownership_period)
VALUES
  ('BD-ZZRG-ZZRY-2026-03-31', 'ZZRG', 'ZZRY', '2026-03-31', 100, 0, 'USD', 900, 'ZZ-OP-ZZRY');
INSERT INTO epm_staging.business_disposal_proceeds
  (parent, idx, component, amount, currency, settlement_date, description)
VALUES
  ('BD-ZZRG-ZZRY-2026-03-31', 1, 'Cash', 900, 'USD', '2026-03-31', 'Cash received at completion');
