-- gate: build gold_ownership_exits gold_entity_ownership gold_consolidated_trial_balance gold_acquisition_adjustments gold_business_combination_journal gold_fx_revaluation gold_goodwill_amortisation_journal gold_nci_attribution_journal gold_business_disposal_journal assert_disposal_hand_table assert_disposal_journal_balances assert_cta_recycled_on_disposal
-- gate: expect assert_disposal_hand_table pass
-- gate: expect assert_disposal_journal_balances pass
-- gate: expect assert_cta_recycled_on_disposal pass
-- Named so it exists (empty): epm_gold.gold_ownership_exit_journal, which assert_disposal_hand_table reads for the
-- K2.4 exits of a retained associate (konsolidat#310).
-- Named so it exists (empty): epm_gold.gold_fully_consolidated_tb, which assert_disposal_hand_table reads for
-- .retained_equity's period after the sale (konsolidat#310 K2.3 review round 2, finding 5).
-- konsolidat#310 Q3 B, PR #424 review finding 4 (LOW): a subsidiary acquired mid-history by a Business Combination,
-- with opening balances, goodwill, FVA and amortisation, sold 100% later. Line 0 and the gain are checked against
-- IFRS 10.B98 by hand. The rate is constant from the acquisition on, so the core's X25 gap (the acquired opening
-- balance is not re-translated; fixture opening_balance_rate_change) does not apply here.
-- Group ZZRG (USD; IFRS; goodwill Amortise over 1 year = 12 Regular periods; Whole period). Entity ZZRM (EUR),
-- 100% full from 2026-03-01 (FY2026 P3) to 2026-05-31, sold by a Business Disposal on 2026-05-31 (P5, its last day).
-- Governed EUR->USD Closing = Average: P1 1.10 | P2 1.15 | P3-P6 1.20.
-- TB (EUR movements): P1 ZZ1100 +600, ZZ1420 +400, ZZ2100 -300, ZZ3000 -700 | P2 ZZ1100 +100, ZZ4000 -100 |
--   P3, P4 ZZ1100 +50, ZZ4000 -50 each | P5 ZZ1100 +30, ZZ4000 -30.
-- Acquisition BC (P3), 100% for 2,460 USD. Acquired balances (EUR): ZZ1100 700 | ZZ1420 400 (FVA +250) |
--   ZZ2100 -300 | ZZ3000 -700 | ZZ3100 -100. At 1.20: net assets 960, FVA 300, goodwill 2,460 - 1,260 = 1,200.
--   Line (0) of the acquisition journal: the balances at the P2 period-end at 1.20: ZZ1100 840 | ZZ1420 480 |
--   ZZ2100 -360 | ZZ3000 -840, and ZZ3100 -120 for the P2 profit still in the P&L.
-- Amortisation: 1,200 / 12 = 100 in P3 and P4; it stops before the disposal period, so 1,000 is carried at P5.
-- Hand computation (USD, Dr positive):
--   carried non-equity balance sheet at P5: ZZ1100 840 + 60 + 60 + 36 = 996 | ZZ1420 480 | ZZ2100 -360;
--     net assets 1,116 = (830 + 400 - 300) x 1.20, the IFRS carrying amount at the disposal date.
--   goodwill 1,000 | FVA 300 (no FVA run-off model) | CTA 0 | NCI 0.
-- Expected journal BD (P5), proceeds 2,700:
--   line 0   Cr ZZ1100 996 | Cr ZZ1420 480 | Dr ZZ2100 360
--   line 101 Cr ZZ1800 1,000 | line 102 Cr ZZ1900 300 | line 111 Dr ZZ1000 2,700
--   line 199 Cr ZZ4950 284: gain = 2,700 - (1,116 + 1,000 + 300) - 0 NCI + 0 CTA (IFRS 10.B98-B99).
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
  ('ZZRG', 'ZZRM', 'ZZRG', 'ZZRM', 1, 1, 'ZZRG/ZZRM', 'ZZRG/ZZRM', 'ZZRG', '');
INSERT INTO epm_staging.consolidation_hierarchy
  (consolidation_group, data_area_id, parent_group, hierarchy_level, path)
VALUES
  ('ZZRG', 'ZZRM', '', 1, 'ZZRG');
INSERT INTO epm_staging.ownership_periods
  (consolidation_group, data_area_id, effective_date, end_date, ownership_pct, consolidation_method, owner_group, owner_data_area_id, is_disposal, disposal_date)
VALUES
  ('ZZRG', 'ZZRM', '2026-03-01', '2026-05-31', 100, 'full', 'ZZRG', '', 1, '2026-05-31');
INSERT INTO epm_staging.entities
  (data_area_id, entity_name, parent_entity, is_group, status, accounting_currency, country, erp_source)
VALUES
  ('ZZRM', 'ZZ Disposed Subsidiary', 'ZZRG', 0, 'Active', 'EUR', 'DE', '');
INSERT INTO epm_silver.silver_entity_currencies
  (data_area_id, accounting_currency)
VALUES
  ('ZZRM', 'EUR');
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
  ('ZZRG', '', 'ZZ Disposal Group', 'USD',
   'partial', 'IFRS', 'Amortise', 'Expense', 'Off', 'Recognise gain',
   'ZZ1800', 'ZZ1900', 'ZZ3500', 'ZZ3400', '',
   'ZZ4950', 'ZZ1000', 'Whole period', '',
   'ZZ6900', 1),
  ('ZZRG', 'ZZRM', 'ZZ Disposed Subsidiary', 'USD',
   '', '', '', '', '', '',
   '', '', '', '', '',
   '', '', '', '',
   '', 0);
INSERT INTO epm_gold.currencies
  (currency_code, currency_name, symbol, minor_unit, usd_log10)
VALUES
  ('USD', 'US Dollar', '$', 2, 0),
  ('EUR', 'Euro', 'E', 2, 0);
INSERT INTO epm_staging.fiscal_periods
  (fiscal_year, fiscal_period, period_code, period_label, period_type, start_date, end_date, quarter, status)
VALUES
  (2026, 1, 'FY2026-P01', 'Jan 2026', 'Regular', '2026-01-01', '2026-01-31', 'Q1', 'Open'),
  (2026, 2, 'FY2026-P02', 'Feb 2026', 'Regular', '2026-02-01', '2026-02-28', 'Q1', 'Open'),
  (2026, 3, 'FY2026-P03', 'Mar 2026', 'Regular', '2026-03-01', '2026-03-31', 'Q1', 'Open'),
  (2026, 4, 'FY2026-P04', 'Apr 2026', 'Regular', '2026-04-01', '2026-04-30', 'Q2', 'Open'),
  (2026, 5, 'FY2026-P05', 'May 2026', 'Regular', '2026-05-01', '2026-05-31', 'Q2', 'Open'),
  (2026, 6, 'FY2026-P06', 'Jun 2026', 'Regular', '2026-06-01', '2026-06-30', 'Q2', 'Open'),
  (2026, 7, 'FY2026-P07', 'Jul 2026', 'Regular', '2026-07-01', '2026-07-31', 'Q3', 'Open'),
  (2026, 8, 'FY2026-P08', 'Aug 2026', 'Regular', '2026-08-01', '2026-08-31', 'Q3', 'Open'),
  (2026, 9, 'FY2026-P09', 'Sep 2026', 'Regular', '2026-09-01', '2026-09-30', 'Q3', 'Open'),
  (2026, 10, 'FY2026-P10', 'Oct 2026', 'Regular', '2026-10-01', '2026-10-31', 'Q4', 'Open'),
  (2026, 11, 'FY2026-P11', 'Nov 2026', 'Regular', '2026-11-01', '2026-11-30', 'Q4', 'Open'),
  (2026, 12, 'FY2026-P12', 'Dec 2026', 'Regular', '2026-12-01', '2026-12-31', 'Q4', 'Open');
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
  ('USD', 'EUR', 2026, 1, 'Closing', 1.10, 'ZZ-GER-2026-01', 'ZZACT'),
  ('USD', 'EUR', 2026, 1, 'Average', 1.10, 'ZZ-GER-2026-01', 'ZZACT'),
  ('USD', 'EUR', 2026, 2, 'Closing', 1.15, 'ZZ-GER-2026-02', 'ZZACT'),
  ('USD', 'EUR', 2026, 2, 'Average', 1.15, 'ZZ-GER-2026-02', 'ZZACT'),
  ('USD', 'EUR', 2026, 3, 'Closing', 1.20, 'ZZ-GER-2026-03', 'ZZACT'),
  ('USD', 'EUR', 2026, 3, 'Average', 1.20, 'ZZ-GER-2026-03', 'ZZACT'),
  ('USD', 'EUR', 2026, 4, 'Closing', 1.20, 'ZZ-GER-2026-04', 'ZZACT'),
  ('USD', 'EUR', 2026, 4, 'Average', 1.20, 'ZZ-GER-2026-04', 'ZZACT'),
  ('USD', 'EUR', 2026, 5, 'Closing', 1.20, 'ZZ-GER-2026-05', 'ZZACT'),
  ('USD', 'EUR', 2026, 5, 'Average', 1.20, 'ZZ-GER-2026-05', 'ZZACT'),
  ('USD', 'EUR', 2026, 6, 'Closing', 1.20, 'ZZ-GER-2026-06', 'ZZACT'),
  ('USD', 'EUR', 2026, 6, 'Average', 1.20, 'ZZ-GER-2026-06', 'ZZACT');
INSERT INTO epm_gold.gold_trial_balance_by_partner
  (data_area_id, fiscal_year, fiscal_period, main_account, account_name, account_type_name, is_balance_sheet, is_pnl, partner_data_area_id, period_debit, period_credit, period_net_amount, transaction_count)
VALUES
  ('ZZRM', 2026, 1, 'ZZ1100', 'ZZ receivables', 'Asset', 1, 0, '', 600, 0, 600, 1),
  ('ZZRM', 2026, 1, 'ZZ1420', 'ZZ plant', 'Asset', 1, 0, '', 400, 0, 400, 1),
  ('ZZRM', 2026, 1, 'ZZ2100', 'ZZ payables', 'Liability', 1, 0, '', 0, 300, -300, 1),
  ('ZZRM', 2026, 1, 'ZZ3000', 'ZZ share capital', 'Equity', 1, 0, '', 0, 700, -700, 1),
  ('ZZRM', 2026, 2, 'ZZ1100', 'ZZ receivables', 'Asset', 1, 0, '', 100, 0, 100, 1),
  ('ZZRM', 2026, 2, 'ZZ4000', 'ZZ revenue', 'Revenue', 0, 1, '', 0, 100, -100, 1),
  ('ZZRM', 2026, 3, 'ZZ1100', 'ZZ receivables', 'Asset', 1, 0, '', 50, 0, 50, 1),
  ('ZZRM', 2026, 3, 'ZZ4000', 'ZZ revenue', 'Revenue', 0, 1, '', 0, 50, -50, 1),
  ('ZZRM', 2026, 4, 'ZZ1100', 'ZZ receivables', 'Asset', 1, 0, '', 50, 0, 50, 1),
  ('ZZRM', 2026, 4, 'ZZ4000', 'ZZ revenue', 'Revenue', 0, 1, '', 0, 50, -50, 1),
  ('ZZRM', 2026, 5, 'ZZ1100', 'ZZ receivables', 'Asset', 1, 0, '', 30, 0, 30, 1),
  ('ZZRM', 2026, 5, 'ZZ4000', 'ZZ revenue', 'Revenue', 0, 1, '', 0, 30, -30, 1);
INSERT INTO epm_gold.gold_trial_balance
  (data_area_id, fiscal_year, fiscal_period, main_account, account_name, account_type_name, is_balance_sheet, is_pnl, period_debit, period_credit, period_net_amount, transaction_count)
VALUES
  ('ZZRM', 2026, 1, 'ZZ1100', 'ZZ receivables', 'Asset', 1, 0, 600, 0, 600, 1),
  ('ZZRM', 2026, 1, 'ZZ1420', 'ZZ plant', 'Asset', 1, 0, 400, 0, 400, 1),
  ('ZZRM', 2026, 1, 'ZZ2100', 'ZZ payables', 'Liability', 1, 0, 0, 300, -300, 1),
  ('ZZRM', 2026, 1, 'ZZ3000', 'ZZ share capital', 'Equity', 1, 0, 0, 700, -700, 1),
  ('ZZRM', 2026, 2, 'ZZ1100', 'ZZ receivables', 'Asset', 1, 0, 100, 0, 100, 1),
  ('ZZRM', 2026, 2, 'ZZ4000', 'ZZ revenue', 'Revenue', 0, 1, 0, 100, -100, 1),
  ('ZZRM', 2026, 3, 'ZZ1100', 'ZZ receivables', 'Asset', 1, 0, 50, 0, 50, 1),
  ('ZZRM', 2026, 3, 'ZZ4000', 'ZZ revenue', 'Revenue', 0, 1, 0, 50, -50, 1),
  ('ZZRM', 2026, 4, 'ZZ1100', 'ZZ receivables', 'Asset', 1, 0, 50, 0, 50, 1),
  ('ZZRM', 2026, 4, 'ZZ4000', 'ZZ revenue', 'Revenue', 0, 1, 0, 50, -50, 1),
  ('ZZRM', 2026, 5, 'ZZ1100', 'ZZ receivables', 'Asset', 1, 0, 30, 0, 30, 1),
  ('ZZRM', 2026, 5, 'ZZ4000', 'ZZ revenue', 'Revenue', 0, 1, 0, 30, -30, 1);
INSERT INTO epm_staging.business_combinations
  (name, consolidation_group, acquired_entity, acquisition_date, share_acquired_pct, consideration_currency, total_consideration, net_assets_acquired, fair_value_adjustments, goodwill, bargain_purchase_gain, nci_at_acquisition, ownership_period, nci_measurement)
VALUES
  ('BC-ZZRG-ZZRM-2026-03-01', 'ZZRG', 'ZZRM', '2026-03-01', 100, 'USD', 2460, 960, 300, 1200, 0, 0, 'ZZ-OP-ZZRM', 'partial');
INSERT INTO epm_staging.business_combination_consideration
  (parent, idx, component, amount, currency, settlement_date, description)
VALUES
  ('BC-ZZRG-ZZRM-2026-03-01', 1, 'Cash', 2460, 'USD', '2026-03-01', 'Cash paid at completion');
INSERT INTO epm_staging.business_combination_acquired_balances
  (parent, idx, main_account, book_amount, fair_value_adjustment, note)
VALUES
  ('BC-ZZRG-ZZRM-2026-03-01', 1, 'ZZ1100', 700, 0, 'ZZ receivables'),
  ('BC-ZZRG-ZZRM-2026-03-01', 2, 'ZZ1420', 400, 250, 'ZZ plant'),
  ('BC-ZZRG-ZZRM-2026-03-01', 3, 'ZZ2100', -300, 0, 'ZZ payables'),
  ('BC-ZZRG-ZZRM-2026-03-01', 4, 'ZZ3000', -700, 0, 'ZZ share capital'),
  ('BC-ZZRG-ZZRM-2026-03-01', 5, 'ZZ3100', -100, 0, 'ZZ retained earnings');
INSERT INTO epm_staging.business_disposals
  (name, consolidation_group, disposed_entity, disposal_date, share_disposed_pct, retained_interest_pct, proceeds_currency, total_proceeds, ownership_period)
VALUES
  ('BD-ZZRG-ZZRM-2026-05-31', 'ZZRG', 'ZZRM', '2026-05-31', 100, 0, 'USD', 2700, 'ZZ-OP-ZZRM');
INSERT INTO epm_staging.business_disposal_proceeds
  (parent, idx, component, amount, currency, settlement_date, description)
VALUES
  ('BD-ZZRG-ZZRM-2026-05-31', 1, 'Cash', 2700, 'USD', '2026-05-31', 'Cash received at completion');
