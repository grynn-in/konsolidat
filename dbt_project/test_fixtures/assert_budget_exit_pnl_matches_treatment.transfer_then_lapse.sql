-- gate: build gold_budget_entity_ownership gold_consolidated_budget_tb gold_budget_ownership_exits gold_budget_equity_method gold_fully_consolidated_budget assert_budget_exit_pnl_matches_treatment assert_budget_consolidated_balances
-- gate: expect gold_fully_consolidated_budget built
-- gate: expect assert_budget_exit_pnl_matches_treatment pass
-- gate: expect assert_budget_consolidated_balances pass
-- konsolidat#652 review, finding 1 (budget twin): the exit's cut is the end of the link whose ending took E out of the
-- group. A link end that a transfer continues, followed by a lapsed method declaration, cuts nothing.
-- The graph (konsol#117): group ZZT holds ZZTA, ZZTB and ZZTC 100% (full). ZZTD is held 50% at equity by A and 50% by B,
-- eff 1.00 along two equity paths, so the method must be declared: ZZT declares full from 2020-01-01 to 2026-03-31.
-- On 11 Mar A's 50% moves to C (owner to owner): A's link row ends 2026-03-10, C's starts 2026-03-11. ZZTD stays
-- consolidated through March (paths B and C), and the declaration lapses from April, so the first period out (F) is
-- FY2026 P4. The only link end in the window is 10 Mar, and C picks that node up the next day: no link end caused the
-- exit, a lapse did. So there is no mid-period cut in P3, where ZZTD was consolidated all month.
-- ZZTD budgets in EUR (Cycle ZZ-CY-X1, FY2026, layer base); P3: ZZ4000 -310, ZZ5000 +210. The root declares 'Pro-rate by days'
-- and 'Follow ownership'. Expected: no line 105 (post_exit_pnl) in P3; P3 keeps its whole P&L (keep = 1).
-- RED before the fix: the exit's date was 10 Mar (max end_date in the window), so line 105 cut 21/31 of P3 and the test
-- flags ZZ4000 and ZZ5000.
-- The models also read these declared sources, empty here: epm_staging.historical_equity_rates, epm_staging.business_disposals.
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
  ('ZZTD', 'EUR');
-- The live groups table may predate these columns: add them to the scratch clone first.
ALTER TABLE epm_gold.consolidation_groups ADD COLUMN IF NOT EXISTS nci_account String DEFAULT '';
ALTER TABLE epm_gold.consolidation_groups ADD COLUMN IF NOT EXISTS disposal_gain_loss_account String DEFAULT '';
ALTER TABLE epm_gold.consolidation_groups ADD COLUMN IF NOT EXISTS partial_period_treatment String DEFAULT '';
ALTER TABLE epm_gold.consolidation_groups ADD COLUMN IF NOT EXISTS exit_gain_loss_account String DEFAULT '';
ALTER TABLE epm_gold.consolidation_groups ADD COLUMN IF NOT EXISTS budget_exit_treatment String DEFAULT '';
INSERT INTO epm_gold.consolidation_groups
  (consolidation_group, data_area_id, entity_name, reporting_currency, nci_account, disposal_gain_loss_account, partial_period_treatment, exit_gain_loss_account, budget_exit_treatment)
VALUES
  ('ZZT', '', 'ZZ Transfer Group', 'USD', 'ZZ3500', 'ZZ4970', 'Pro-rate by days', 'ZZ4960', 'Follow ownership'),
  ('ZZTA', '', 'ZZ Member A', 'USD', '', '', '', '', ''),
  ('ZZTB', '', 'ZZ Member B', 'USD', '', '', '', '', ''),
  ('ZZTC', '', 'ZZ Member C', 'USD', '', '', '', '', ''),
  ('ZZTA', 'ZZTD', 'ZZ Transferred D', 'USD', '', '', '', '', '');
ALTER TABLE epm_staging.consolidation_ancestry ADD COLUMN IF NOT EXISTS path_id String, ADD COLUMN IF NOT EXISTS link_owner_group String, ADD COLUMN IF NOT EXISTS link_owner_data_area_id String;
ALTER TABLE epm_staging.ownership_periods ADD COLUMN IF NOT EXISTS owner_group String, ADD COLUMN IF NOT EXISTS owner_data_area_id String, MODIFY ORDER BY (consolidation_group, data_area_id, effective_date, owner_group, owner_data_area_id);
CREATE TABLE IF NOT EXISTS epm_staging.consolidation_method_declarations (consolidation_group String, data_area_id String, consolidation_method String, effective_date Date, end_date Date DEFAULT '9999-12-31', reason String, updated_at DateTime DEFAULT now()) ENGINE = ReplacingMergeTree(updated_at) ORDER BY (consolidation_group, data_area_id, effective_date);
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
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZTD', 2026, 1, 'ZZ1000', '', '', 'base', 'EUR', 500, 'manual', 'Manual (as-entered)', 1, 500, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZTD', 2026, 1, 'ZZ4000', '', '', 'base', 'EUR', -400, 'manual', 'Manual (as-entered)', 1, -400, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZTD', 2026, 2, 'ZZ1000', '', '', 'base', 'EUR', 100, 'manual', 'Manual (as-entered)', 1, 100, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZTD', 2026, 2, 'ZZ2000', '', '', 'base', 'EUR', -50, 'manual', 'Manual (as-entered)', 1, -50, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZTD', 2026, 2, 'ZZ4000', '', '', 'base', 'EUR', -100, 'manual', 'Manual (as-entered)', 1, -100, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZTD', 2026, 2, 'ZZ5000', '', '', 'base', 'EUR', 50, 'manual', 'Manual (as-entered)', 1, 50, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZTD', 2026, 3, 'ZZ1000', '', '', 'base', 'EUR', 100, 'manual', 'Manual (as-entered)', 1, 100, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZTD', 2026, 3, 'ZZ4000', '', '', 'base', 'EUR', -310, 'manual', 'Manual (as-entered)', 1, -310, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZTD', 2026, 3, 'ZZ5000', '', '', 'base', 'EUR', 210, 'manual', 'Manual (as-entered)', 1, 210, '');
