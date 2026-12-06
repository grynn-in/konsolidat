-- gate: build gold_ownership_exits gold_entity_ownership gold_consolidated_trial_balance gold_acquisition_adjustments gold_business_combination_journal gold_business_disposal_journal gold_consolidation_adjustments gold_equity_method_associates gold_fx_revaluation gold_goodwill_amortisation_journal gold_ic_reconciliation gold_ic_eliminations gold_nci_attribution_journal gold_ownership_exit_journal gold_ic_side_slices gold_fully_consolidated_tb assert_exit_journal_pnl_matches_treatment assert_exit_derecognises_carried
-- gate: expect assert_exit_journal_pnl_matches_treatment pass
-- gate: expect assert_exit_derecognises_carried pass
-- konsolidat#652 review, finding 1: the exit's cut is the end of the link whose ending took E out of the group. A link end
-- that a transfer continues, followed by a lapsed method declaration, cuts nothing.
-- The graph (konsol#117): group ZZT holds ZZTA, ZZTB and ZZTC 100% (full). ZZTD is held 50% at equity by A and 50% by B,
-- eff 1.00 along two equity paths, so the method must be declared: ZZT declares full from 2020-01-01 to 2026-03-31.
-- On 11 Mar A's 50% moves to C (owner to owner): A's link row ends 2026-03-10, C's starts 2026-03-11. ZZTD stays
-- consolidated through March (paths B and C), and the declaration lapses from April, so the first period out (F) is
-- FY2026 P4. The only link end in the window is 10 Mar, and C picks that node up the next day: no link end caused the
-- exit, a lapse did. So there is no mid-period cut in P3, where ZZTD was consolidated all month.
-- ZZTD books in USD (every rate 1.0). P3: ZZ4000 Cr 310, ZZ5000 Dr 210. The root declares 'Pro-rate by days'.
-- Expected: no line 106 (post_exit_pnl); P3 keeps its whole P&L. The exit journal still derecognises ZZTD in P3.
-- RED before the fix: ownership_exits() took max(end_date) over every link end in the window, 10 Mar, as the exit's date,
-- so the journal cut 21/31 of P3 (line 106 ZZ4000 +210.00, ZZ5000 -142.26) and the test flags 2 rows.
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
ALTER TABLE epm_staging.group_exchange_rates ADD COLUMN IF NOT EXISTS rate_set String;
INSERT INTO epm_staging.consolidation_ancestry
  (consolidation_group, data_area_id, link_group, link_data_area_id, link_depth, depth, path, path_id, link_owner_group, link_owner_data_area_id)
VALUES
  ('ZZT', 'ZZTA', 'ZZTA', 'ZZTA', 1, 1, 'ZZT/ZZTA', 'ZZT/ZZTA', 'ZZT', ''),
  ('ZZT', 'ZZTB', 'ZZTB', 'ZZTB', 1, 1, 'ZZT/ZZTB', 'ZZT/ZZTB', 'ZZT', ''),
  ('ZZT', 'ZZTC', 'ZZTC', 'ZZTC', 1, 1, 'ZZT/ZZTC', 'ZZT/ZZTC', 'ZZT', ''),
  ('ZZT', 'ZZTD', 'ZZTA', 'ZZTA', 1, 2, 'ZZT/ZZTA/ZZTD', 'ZZT/ZZTA/ZZTD', 'ZZT', ''),
  ('ZZT', 'ZZTD', 'ZZTA', 'ZZTD', 2, 2, 'ZZT/ZZTA/ZZTD', 'ZZT/ZZTA/ZZTD', 'ZZTA', 'ZZTA'),
  ('ZZT', 'ZZTD', 'ZZTB', 'ZZTB', 1, 2, 'ZZT/ZZTB/ZZTD', 'ZZT/ZZTB/ZZTD', 'ZZT', ''),
  ('ZZT', 'ZZTD', 'ZZTA', 'ZZTD', 2, 2, 'ZZT/ZZTB/ZZTD', 'ZZT/ZZTB/ZZTD', 'ZZTB', 'ZZTB'),
  ('ZZT', 'ZZTD', 'ZZTC', 'ZZTC', 1, 2, 'ZZT/ZZTC/ZZTD', 'ZZT/ZZTC/ZZTD', 'ZZT', ''),
  ('ZZT', 'ZZTD', 'ZZTA', 'ZZTD', 2, 2, 'ZZT/ZZTC/ZZTD', 'ZZT/ZZTC/ZZTD', 'ZZTC', 'ZZTC');
INSERT INTO epm_staging.ownership_periods
  (consolidation_group, data_area_id, effective_date, end_date, ownership_pct, consolidation_method, owner_group, owner_data_area_id, is_disposal, disposal_date)
VALUES
  ('ZZTA', 'ZZTA', '2020-01-01', '2149-06-06', 100, 'full', 'ZZT', '', 0, '9999-12-31'),
  ('ZZTB', 'ZZTB', '2020-01-01', '2149-06-06', 100, 'full', 'ZZT', '', 0, '9999-12-31'),
  ('ZZTC', 'ZZTC', '2020-01-01', '2149-06-06', 100, 'full', 'ZZT', '', 0, '9999-12-31'),
  ('ZZTA', 'ZZTD', '2020-01-01', '2026-03-10', 50, 'equity', 'ZZTA', 'ZZTA', 0, '9999-12-31'),
  ('ZZTA', 'ZZTD', '2026-03-11', '2149-06-06', 50, 'equity', 'ZZTC', 'ZZTC', 0, '9999-12-31'),
  ('ZZTA', 'ZZTD', '2020-01-01', '2149-06-06', 50, 'equity', 'ZZTB', 'ZZTB', 0, '9999-12-31');
INSERT INTO epm_staging.consolidation_method_declarations
  (consolidation_group, data_area_id, consolidation_method, effective_date, end_date, reason)
VALUES
  ('ZZT', 'ZZTD', 'full', '2020-01-01', '2026-03-31', 'ZZ fixture: ZZT controls ZZTD through two equity stakes until 31 Mar 2026');
INSERT INTO epm_staging.entities
  (data_area_id, entity_name, parent_entity, is_group, status, accounting_currency, country, erp_source)
VALUES
  ('ZZTD', 'ZZ Transferred D', 'ZZTA', 0, 'Active', 'USD', 'DE', '');
INSERT INTO epm_silver.silver_entity_currencies
  (data_area_id, accounting_currency)
VALUES
  ('ZZTD', 'USD');
INSERT INTO epm_silver.silver_main_accounts
  (main_account_id, account_name, account_type, account_type_name, is_pnl, is_balance_sheet, is_equity, fx_method, is_posting, is_retained_earnings, uses_historical_rate)
VALUES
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
  ('ZZ4960', 'ZZ gain or loss on exit', 'Revenue', 'Revenue', 1, 0, 0, 'average', 1, 0, 0),
  ('ZZ5000', 'ZZ cost', 'Expense', 'Expense', 1, 0, 0, 'average', 1, 0, 0);
INSERT INTO epm_gold.consolidation_groups
  (consolidation_group, data_area_id, entity_name, reporting_currency,
   nci_measurement, accounting_framework, goodwill_treatment, acquisition_costs_treatment, measurement_period, bargain_purchase,
   goodwill_account, fair_value_adjustment_account, investment_account, nci_account, bargain_purchase_gain_account,
   disposal_gain_loss_account, disposal_proceeds_account, partial_period_treatment, exit_gain_loss_account)
VALUES
  ('ZZT', '', 'ZZ Transfer Group', 'USD',
   'partial', 'IFRS', 'Impairment only', 'Expense', 'Off', 'Recognise gain',
   'ZZ1800', 'ZZ1900', 'ZZ3500', 'ZZ3400', '',
   '', '', 'Pro-rate by days', 'ZZ4960'),
  ('ZZTA', '', 'ZZ Member A', 'USD', '', '', '', '', '', '', '', '', '', '', '', '', '', '', ''),
  ('ZZTB', '', 'ZZ Member B', 'USD', '', '', '', '', '', '', '', '', '', '', '', '', '', '', ''),
  ('ZZTC', '', 'ZZ Member C', 'USD', '', '', '', '', '', '', '', '', '', '', '', '', '', '', ''),
  ('ZZTA', 'ZZTD', 'ZZ Transferred D', 'USD', '', '', '', '', '', '', '', '', '', '', '', '', '', '', '');
INSERT INTO epm_staging.fiscal_periods
  (fiscal_year, fiscal_period, period_code, period_label, period_type, start_date, end_date, quarter, status)
VALUES
  (2026, 1, 'FY2026-P01', 'Jan 2026', 'Regular', '2026-01-01', '2026-01-31', 'Q1', 'Open'),
  (2026, 2, 'FY2026-P02', 'Feb 2026', 'Regular', '2026-02-01', '2026-02-28', 'Q1', 'Open'),
  (2026, 3, 'FY2026-P03', 'Mar 2026', 'Regular', '2026-03-01', '2026-03-31', 'Q1', 'Open'),
  (2026, 4, 'FY2026-P04', 'Apr 2026', 'Regular', '2026-04-01', '2026-04-30', 'Q2', 'Open'),
  (2026, 5, 'FY2026-P05', 'May 2026', 'Regular', '2026-05-01', '2026-05-31', 'Q2', 'Open');
INSERT INTO epm_gold.currencies
  (currency_code, currency_name, symbol, minor_unit, usd_log10)
VALUES
  ('USD', 'US Dollar', '$', 2, 0);
-- konsol#348 S4-Q7 (a): the one Rate Set flagged Is Actuals.
INSERT INTO epm_staging.rate_sets
  (rate_set, label, is_actuals)
VALUES
  ('ZZACT', 'ZZ actuals', 1);
INSERT INTO epm_gold.gold_trial_balance_by_partner
  (data_area_id, fiscal_year, fiscal_period, main_account, account_name, account_type_name, is_balance_sheet, is_pnl, partner_data_area_id, period_debit, period_credit, period_net_amount, transaction_count)
VALUES
  ('ZZTD', 2026, 1, 'ZZ1100', 'ZZ receivables', 'Asset', 1, 0, '', 1000, 0, 1000, 1),
  ('ZZTD', 2026, 1, 'ZZ3000', 'ZZ share capital', 'Equity', 1, 0, '', 0, 200, -200, 1),
  ('ZZTD', 2026, 1, 'ZZ3100', 'ZZ retained earnings', 'Equity', 1, 0, '', 0, 800, -800, 1),
  ('ZZTD', 2026, 2, 'ZZ1100', 'ZZ receivables', 'Asset', 1, 0, '', 300, 0, 300, 1),
  ('ZZTD', 2026, 2, 'ZZ5000', 'ZZ cost', 'Expense', 0, 1, '', 200, 0, 200, 1),
  ('ZZTD', 2026, 2, 'ZZ4000', 'ZZ revenue', 'Revenue', 0, 1, '', 0, 500, -500, 1),
  ('ZZTD', 2026, 3, 'ZZ1100', 'ZZ receivables', 'Asset', 1, 0, '', 100, 0, 100, 1),
  ('ZZTD', 2026, 3, 'ZZ5000', 'ZZ cost', 'Expense', 0, 1, '', 210, 0, 210, 1),
  ('ZZTD', 2026, 3, 'ZZ4000', 'ZZ revenue', 'Revenue', 0, 1, '', 0, 310, -310, 1);
INSERT INTO epm_gold.gold_trial_balance
  (data_area_id, fiscal_year, fiscal_period, main_account, account_name, account_type_name, is_balance_sheet, is_pnl, period_debit, period_credit, period_net_amount, transaction_count)
VALUES
  ('ZZTD', 2026, 1, 'ZZ1100', 'ZZ receivables', 'Asset', 1, 0, 1000, 0, 1000, 1),
  ('ZZTD', 2026, 1, 'ZZ3000', 'ZZ share capital', 'Equity', 1, 0, 0, 200, -200, 1),
  ('ZZTD', 2026, 1, 'ZZ3100', 'ZZ retained earnings', 'Equity', 1, 0, 0, 800, -800, 1),
  ('ZZTD', 2026, 2, 'ZZ1100', 'ZZ receivables', 'Asset', 1, 0, 300, 0, 300, 1),
  ('ZZTD', 2026, 2, 'ZZ5000', 'ZZ cost', 'Expense', 0, 1, 200, 0, 200, 1),
  ('ZZTD', 2026, 2, 'ZZ4000', 'ZZ revenue', 'Revenue', 0, 1, 0, 500, -500, 1),
  ('ZZTD', 2026, 3, 'ZZ1100', 'ZZ receivables', 'Asset', 1, 0, 100, 0, 100, 1),
  ('ZZTD', 2026, 3, 'ZZ5000', 'ZZ cost', 'Expense', 0, 1, 210, 0, 210, 1),
  ('ZZTD', 2026, 3, 'ZZ4000', 'ZZ revenue', 'Revenue', 0, 1, 0, 310, -310, 1);
