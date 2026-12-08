-- gate: build gold_budget_entity_ownership gold_consolidated_budget_tb gold_budget_ownership_exits gold_budget_equity_method gold_fully_consolidated_budget assert_budget_exit_pnl_matches_treatment assert_budget_consolidated_balances
-- gate: expect gold_fully_consolidated_budget built
-- gate: expect assert_budget_exit_pnl_matches_treatment pass
-- gate: expect assert_budget_consolidated_balances pass
-- konsolidat#652 re-review, finding 1, budget twin: an end inside F does not decide P.
-- Group ZZXG holds the sub-group ZZXA 100% (full), and ZZXA holds ZZXP (EUR) 100% (full), one path. ZZXP's link ends
-- 2026-02-14 and nothing picks it up: that end caused the exit. ZZXA's own link ends 2026-03-10 and a successor starts
-- 2026-03-11. ZZXP is consolidated through February and not in March: F = FY2026 P3, and P = P2, cut on 14 Feb.
-- The rest is assert_budget_exit_pnl_matches_treatment.pro_rate.sql: root 'Pro-rate by days' and 'Follow ownership',
-- f = 14 / 28 = 0.5. Expected P&L in P2 (USD): ZZ4000 -57.50 | ZZ5000 +28.75.
-- RED before the fix: P was P3 (on the continued end 10 Mar), the cut 14 Feb fell outside it and the budget posted no
-- line 105 in P2, so P2 keeps the whole period: the test flags 2 rows (ZZ4000, ZZ5000).
INSERT INTO epm_silver.silver_main_accounts
  (main_account_id, account_name, account_type, account_type_name, is_pnl, is_balance_sheet, is_equity, fx_method, is_posting, is_retained_earnings, uses_historical_rate)
VALUES
  ('ZZ1000', 'ZZ cash', 'Asset', 'Asset', 0, 1, 0, 'closing', 1, 0, 0),
  ('ZZ2000', 'ZZ payables', 'Liability', 'Liability', 0, 1, 0, 'closing', 1, 0, 0),
  ('ZZ3000', 'ZZ retained earnings', 'Equity', 'Equity', 0, 1, 1, 'closing', 1, 1, 0),
  ('ZZ3500', 'ZZ non-controlling interest', 'Equity', 'Equity', 0, 1, 1, 'closing', 1, 0, 0),
  ('ZZ4000', 'ZZ revenue', 'Revenue', 'Revenue', 1, 0, 0, 'average', 1, 0, 0),
  ('ZZ4960', 'ZZ gain or loss on exit', 'Revenue', 'Revenue', 1, 0, 0, 'average', 1, 0, 0),
  ('ZZ4970', 'ZZ gain or loss on disposal', 'Revenue', 'Revenue', 1, 0, 0, 'average', 1, 0, 0),
  ('ZZ5000', 'ZZ cost', 'Expense', 'Expense', 1, 0, 0, 'average', 1, 0, 0);
INSERT INTO epm_silver.silver_entity_currencies
  (data_area_id, accounting_currency)
VALUES
  ('ZZXP', 'EUR');
-- The live groups table may predate these columns: add them to the scratch clone first.
ALTER TABLE epm_gold.consolidation_groups ADD COLUMN IF NOT EXISTS nci_account String DEFAULT '';
ALTER TABLE epm_gold.consolidation_groups ADD COLUMN IF NOT EXISTS disposal_gain_loss_account String DEFAULT '';
ALTER TABLE epm_gold.consolidation_groups ADD COLUMN IF NOT EXISTS partial_period_treatment String DEFAULT '';
ALTER TABLE epm_gold.consolidation_groups ADD COLUMN IF NOT EXISTS exit_gain_loss_account String DEFAULT '';
ALTER TABLE epm_gold.consolidation_groups ADD COLUMN IF NOT EXISTS budget_exit_treatment String DEFAULT '';
INSERT INTO epm_gold.consolidation_groups
  (consolidation_group, data_area_id, entity_name, reporting_currency, nci_account, disposal_gain_loss_account, partial_period_treatment, exit_gain_loss_account, budget_exit_treatment)
VALUES
  ('ZZXG', '', 'ZZ Group', 'USD', 'ZZ3500', 'ZZ4970', 'Pro-rate by days', 'ZZ4960', 'Follow ownership'),
  ('ZZXA', '', 'ZZ Sub-group A', 'USD', '', '', '', '', ''),
  ('ZZXA', 'ZZXP', 'ZZ Entity', 'USD', '', '', '', '', '');
INSERT INTO epm_staging.consolidation_ancestry
  (consolidation_group, data_area_id, link_group, link_data_area_id, link_depth, depth, path, path_id, link_owner_group, link_owner_data_area_id)
VALUES
  ('ZZXG', 'ZZXA', 'ZZXA', 'ZZXA', 1, 1, 'ZZXG/ZZXA', 'ZZXG/ZZXA', 'ZZXG', ''),
  ('ZZXG', 'ZZXP', 'ZZXA', 'ZZXA', 1, 2, 'ZZXG/ZZXA/ZZXP', 'ZZXG/ZZXA/ZZXP', 'ZZXG', ''),
  ('ZZXG', 'ZZXP', 'ZZXA', 'ZZXP', 2, 2, 'ZZXG/ZZXA/ZZXP', 'ZZXG/ZZXA/ZZXP', 'ZZXA', 'ZZXA');
INSERT INTO epm_staging.ownership_periods
  (consolidation_group, data_area_id, effective_date, end_date, ownership_pct, consolidation_method, owner_group, owner_data_area_id)
VALUES
  ('ZZXA', 'ZZXA', '2020-01-01', '2026-03-10', 100, 'full', 'ZZXG', ''),
  ('ZZXA', 'ZZXA', '2026-03-11', '2149-06-06', 100, 'full', 'ZZXG', ''),
  ('ZZXA', 'ZZXP', '2020-01-01', '2026-02-14', 100, 'full', 'ZZXA', 'ZZXA');
INSERT INTO epm_staging.fiscal_periods
  (fiscal_year, fiscal_period, period_code, period_label, period_type, start_date, end_date, quarter, status)
VALUES
  (2026, 1, 'FY2026-P01', 'Jan 2026', 'Regular', '2026-01-01', '2026-01-31', 'Q1', 'Open'),
  (2026, 2, 'FY2026-P02', 'Feb 2026', 'Regular', '2026-02-01', '2026-02-28', 'Q1', 'Open'),
  (2026, 3, 'FY2026-P03', 'Mar 2026', 'Regular', '2026-03-01', '2026-03-31', 'Q1', 'Open'),
  (2026, 4, 'FY2026-P04', 'Apr 2026', 'Regular', '2026-04-01', '2026-04-30', 'Q2', 'Open'),
  (2026, 5, 'FY2026-P05', 'May 2026', 'Regular', '2026-05-01', '2026-05-31', 'Q2', 'Open'),
  (2026, 6, 'FY2026-P06', 'Jun 2026', 'Regular', '2026-06-01', '2026-06-30', 'Q2', 'Open');
INSERT INTO epm_gold.currencies
  (currency_code, currency_name, symbol, minor_unit, usd_log10)
VALUES
  ('EUR', 'Euro', 'E', 2, -0.05),
  ('USD', 'US Dollar', '$', 2, 0);
-- konsol#348 S4-Q7 (a): the one Rate Set flagged Is Actuals, and the budget's set.
INSERT INTO epm_staging.rate_sets
  (rate_set, label, is_actuals)
VALUES
  ('ZZACT', 'ZZ actuals', 1),
  ('ZZBUD', 'ZZ budget 2026', 0);
-- The live rate tables may predate konsol#348's rate_set: add it to the scratch clones first.
ALTER TABLE epm_staging.group_exchange_rates ADD COLUMN IF NOT EXISTS rate_set String;
ALTER TABLE epm_staging.historical_equity_rates ADD COLUMN IF NOT EXISTS to_currency LowCardinality(String);
ALTER TABLE epm_staging.historical_equity_rates ADD COLUMN IF NOT EXISTS rate_set String;
INSERT INTO epm_staging.group_exchange_rates
  (to_currency, from_currency, fiscal_year, fiscal_period, rate_type, rate, document, rate_set)
VALUES
  ('USD', 'EUR', 2026, 1, 'Closing', 1.10, 'ZZ-GER-2026-01-BUD', 'ZZBUD'),
  ('USD', 'EUR', 2026, 1, 'Average', 1.10, 'ZZ-GER-2026-01-BUD', 'ZZBUD'),
  ('USD', 'EUR', 2026, 2, 'Closing', 1.20, 'ZZ-GER-2026-02-BUD', 'ZZBUD'),
  ('USD', 'EUR', 2026, 2, 'Average', 1.15, 'ZZ-GER-2026-02-BUD', 'ZZBUD'),
  ('USD', 'EUR', 2026, 3, 'Closing', 1.25, 'ZZ-GER-2026-03-BUD', 'ZZBUD'),
  ('USD', 'EUR', 2026, 3, 'Average', 1.22, 'ZZ-GER-2026-03-BUD', 'ZZBUD'),
  ('USD', 'EUR', 2026, 4, 'Closing', 1.30, 'ZZ-GER-2026-04-BUD', 'ZZBUD'),
  ('USD', 'EUR', 2026, 4, 'Average', 1.30, 'ZZ-GER-2026-04-BUD', 'ZZBUD'),
  ('USD', 'EUR', 2026, 5, 'Closing', 1.30, 'ZZ-GER-2026-05-BUD', 'ZZBUD'),
  ('USD', 'EUR', 2026, 5, 'Average', 1.30, 'ZZ-GER-2026-05-BUD', 'ZZBUD'),
  ('USD', 'EUR', 2026, 6, 'Closing', 1.30, 'ZZ-GER-2026-06-BUD', 'ZZBUD'),
  ('USD', 'EUR', 2026, 6, 'Average', 1.30, 'ZZ-GER-2026-06-BUD', 'ZZBUD'),
  ('USD', 'EUR', 2026, 1, 'Closing', 1.00, 'ZZ-GER-2026-01', 'ZZACT'),
  ('USD', 'EUR', 2026, 1, 'Average', 1.00, 'ZZ-GER-2026-01', 'ZZACT'),
  ('USD', 'EUR', 2026, 2, 'Closing', 1.00, 'ZZ-GER-2026-02', 'ZZACT'),
  ('USD', 'EUR', 2026, 2, 'Average', 1.00, 'ZZ-GER-2026-02', 'ZZACT'),
  ('USD', 'EUR', 2026, 3, 'Closing', 1.00, 'ZZ-GER-2026-03', 'ZZACT'),
  ('USD', 'EUR', 2026, 3, 'Average', 1.00, 'ZZ-GER-2026-03', 'ZZACT'),
  ('USD', 'EUR', 2026, 4, 'Closing', 1.00, 'ZZ-GER-2026-04', 'ZZACT'),
  ('USD', 'EUR', 2026, 4, 'Average', 1.00, 'ZZ-GER-2026-04', 'ZZACT'),
  ('USD', 'EUR', 2026, 5, 'Closing', 1.00, 'ZZ-GER-2026-05', 'ZZACT'),
  ('USD', 'EUR', 2026, 5, 'Average', 1.00, 'ZZ-GER-2026-05', 'ZZACT'),
  ('USD', 'EUR', 2026, 6, 'Closing', 1.00, 'ZZ-GER-2026-06', 'ZZACT'),
  ('USD', 'EUR', 2026, 6, 'Average', 1.00, 'ZZ-GER-2026-06', 'ZZACT');
-- konsol#348 S4-Q2 (a): the approved Cycle, with the Rate Set it declares (BUD-3).
INSERT INTO epm_staging.budget_cycles
  (name, scenario_id, fiscal_year, rate_set, as_of_date, horizon_periods)
VALUES
  ('ZZ-CY-X1', 'ZZ_PLAN_2026', 2026, 'ZZBUD', '2025-12-31', 12);
-- The budget fact as gold_spread_budget builds it.
ALTER TABLE epm_gold.gold_spread_budget ADD COLUMN IF NOT EXISTS dim_cost_center String;
ALTER TABLE epm_gold.gold_spread_budget ADD COLUMN IF NOT EXISTS dim_department String;
INSERT INTO epm_gold.gold_spread_budget
  (scenario_id, cycle, data_area_id, fiscal_year, fiscal_period, main_account, dim_cost_center, dim_department, layer, currency, annual_amount, spread_profile_id, profile_name, period_weight, period_amount, submitted_by)
VALUES
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZXP', 2026, 1, 'ZZ1000', '', '', 'base', 'EUR', 500, 'manual', 'Manual (as-entered)', 1, 500, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZXP', 2026, 1, 'ZZ4000', '', '', 'base', 'EUR', -400, 'manual', 'Manual (as-entered)', 1, -400, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZXP', 2026, 2, 'ZZ1000', '', '', 'base', 'EUR', 100, 'manual', 'Manual (as-entered)', 1, 100, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZXP', 2026, 2, 'ZZ2000', '', '', 'base', 'EUR', -50, 'manual', 'Manual (as-entered)', 1, -50, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZXP', 2026, 2, 'ZZ4000', '', '', 'base', 'EUR', -100, 'manual', 'Manual (as-entered)', 1, -100, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZXP', 2026, 2, 'ZZ5000', '', '', 'base', 'EUR', 50, 'manual', 'Manual (as-entered)', 1, 50, '');
