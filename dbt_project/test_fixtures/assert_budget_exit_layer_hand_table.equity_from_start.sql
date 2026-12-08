-- gate: build gold_budget_entity_ownership gold_consolidated_budget_tb gold_budget_ownership_exits gold_budget_equity_method gold_fully_consolidated_budget assert_budget_exit_layer_hand_table
-- gate: expect gold_fully_consolidated_budget built
-- gate: expect assert_budget_exit_layer_hand_table pass
-- konsol#660 B2 review, finding 3 (HMD konsol#660 comment 7500860723; standing rule, 8 Dec 2026, NOT the product
-- owner's pick). An associate held at equity from the start, with no earlier exit event (previous_ord = 0), exits
-- bare in P3: the exit reverses the Cycle year's EQ_INVEST to date, per layer, against line 199.
-- ZZEV 'Whole period', Follow ownership, exit_gain_loss_account ZZ4960. ZZEQ (USD) held 25% at 'equity' from
-- 2020-01-01; the link ends 2026-03-31 and nothing continues it: a bare exit, P3. No Business Disposal.
-- ZZEQ's own budget, P1-P3: base ZZ1000 +100 | ZZ4000 -100 each; board ZZ1000 +40 | ZZ4000 -40 each.
-- Hand values: pick-up (equity_method) each of P1-P3: base EQ_INCOME -25 | EQ_INVEST +25; board EQ_INCOME -10 |
--   EQ_INVEST +10. P3 exit (ownership_exit): base EQ_INVEST -75 | ZZ4960 +75; board EQ_INVEST -30 | ZZ4960 +30.
-- No line 0, 105 or 106: ZZEQ is not consolidated, and kept no stake.
CREATE TABLE IF NOT EXISTS epm_staging.business_disposals (name String, consolidation_group String, disposed_entity String, disposal_date Date, share_disposed_pct Float64, retained_interest_pct Float64, proceeds_currency String, total_proceeds Float64, ownership_period String, retained_interest_fair_value Float64 DEFAULT 0, retained_interest_currency String DEFAULT '', retained_interest_method String DEFAULT '', retained_ownership_period String DEFAULT '') ENGINE = MergeTree ORDER BY name;
INSERT INTO epm_silver.silver_main_accounts
  (main_account_id, account_name, account_type, account_type_name, is_pnl, is_balance_sheet, is_equity, fx_method, is_posting, is_retained_earnings, uses_historical_rate)
VALUES
  ('ZZ1000', 'ZZ cash', 'Asset', 'Asset', 0, 1, 0, 'closing', 1, 0, 0),
  ('ZZ3000', 'ZZ retained earnings', 'Equity', 'Equity', 0, 1, 1, 'closing', 1, 1, 0),
  ('ZZ3500', 'ZZ non-controlling interest', 'Equity', 'Equity', 0, 1, 1, 'closing', 1, 0, 0),
  ('ZZ3600', 'ZZ retained interest', 'Asset', 'Asset', 0, 1, 0, 'closing', 1, 0, 0),
  ('ZZ4000', 'ZZ revenue', 'Revenue', 'Revenue', 1, 0, 0, 'average', 1, 0, 0),
  ('ZZ4960', 'ZZ gain or loss on exit', 'Revenue', 'Revenue', 1, 0, 0, 'average', 1, 0, 0),
  ('ZZ4970', 'ZZ gain or loss on disposal', 'Revenue', 'Revenue', 1, 0, 0, 'average', 1, 0, 0);
-- The live groups table may predate these columns: add them to the scratch clone first.
ALTER TABLE epm_gold.consolidation_groups ADD COLUMN IF NOT EXISTS nci_account String DEFAULT '';
ALTER TABLE epm_gold.consolidation_groups ADD COLUMN IF NOT EXISTS disposal_gain_loss_account String DEFAULT '';
ALTER TABLE epm_gold.consolidation_groups ADD COLUMN IF NOT EXISTS partial_period_treatment String DEFAULT '';
ALTER TABLE epm_gold.consolidation_groups ADD COLUMN IF NOT EXISTS exit_gain_loss_account String DEFAULT '';
ALTER TABLE epm_gold.consolidation_groups ADD COLUMN IF NOT EXISTS budget_exit_treatment String DEFAULT '';
ALTER TABLE epm_gold.consolidation_groups ADD COLUMN IF NOT EXISTS retained_interest_account String DEFAULT '';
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
  ('GBP', 'Pound sterling', 'L', 2, -0.1),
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
-- EUR -> USD: the budget set ZZBUD closes P3 at 1.25, the actuals set ZZACT at 1.00. No GBP rate in either set.
INSERT INTO epm_staging.group_exchange_rates
  (to_currency, from_currency, fiscal_year, fiscal_period, rate_type, rate, document, rate_set)
VALUES
  ('USD', 'EUR', 2026, 3, 'Closing', 1.25, 'ZZ-GER-2026-03-BUD', 'ZZBUD'),
  ('USD', 'EUR', 2026, 3, 'Average', 1.22, 'ZZ-GER-2026-03-BUD', 'ZZBUD'),
  ('USD', 'EUR', 2026, 3, 'Closing', 1.00, 'ZZ-GER-2026-03', 'ZZACT'),
  ('USD', 'EUR', 2026, 3, 'Average', 1.00, 'ZZ-GER-2026-03', 'ZZACT');
-- konsol#348 S4-Q2 (a): the approved Cycle, with the Rate Set it declares (BUD-3).
INSERT INTO epm_staging.budget_cycles
  (name, scenario_id, fiscal_year, rate_set, as_of_date, horizon_periods)
VALUES
  ('ZZ-CY-X1', 'ZZ_PLAN_2026', 2026, 'ZZBUD', '2025-12-31', 12);
-- The budget fact as gold_spread_budget builds it.
ALTER TABLE epm_gold.gold_spread_budget ADD COLUMN IF NOT EXISTS dim_cost_center String;
ALTER TABLE epm_gold.gold_spread_budget ADD COLUMN IF NOT EXISTS dim_department String;

INSERT INTO epm_silver.silver_entity_currencies
  (data_area_id, accounting_currency)
VALUES
  ('ZZEQ', 'USD');
INSERT INTO epm_gold.consolidation_groups
  (consolidation_group, data_area_id, entity_name, reporting_currency, nci_account, disposal_gain_loss_account, partial_period_treatment, exit_gain_loss_account, budget_exit_treatment, retained_interest_account)
VALUES
  ('ZZEV', '', 'ZZ Group ZZEV', 'USD', 'ZZ3500', 'ZZ4970', 'Whole period', 'ZZ4960', 'Follow ownership', 'ZZ3600'),
  ('ZZEV', 'ZZEQ', 'ZZ Entity ZZEQ', 'USD', '', '', '', '', '', '');
INSERT INTO epm_staging.consolidation_ancestry
  (consolidation_group, data_area_id, link_group, link_data_area_id, link_depth, depth, path, path_id, link_owner_group, link_owner_data_area_id)
VALUES
  ('ZZEV', 'ZZEQ', 'ZZEV', 'ZZEQ', 1, 1, 'ZZEV/ZZEQ', 'ZZEV/ZZEQ', 'ZZEV', '');
INSERT INTO epm_staging.ownership_periods
  (consolidation_group, data_area_id, effective_date, end_date, ownership_pct, consolidation_method, owner_group, owner_data_area_id, is_disposal, disposal_date)
VALUES
  ('ZZEV', 'ZZEQ', '2020-01-01', '2026-03-31', 25, 'equity', 'ZZEV', '', 0, '9999-12-31');
INSERT INTO epm_gold.gold_spread_budget
  (scenario_id, cycle, data_area_id, fiscal_year, fiscal_period, main_account, dim_cost_center, dim_department, layer, currency, annual_amount, spread_profile_id, profile_name, period_weight, period_amount, submitted_by)
VALUES
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZEQ', 2026, 1, 'ZZ1000', '', '', 'base', 'USD', 100, 'manual', 'Manual (as-entered)', 1, 100, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZEQ', 2026, 1, 'ZZ4000', '', '', 'base', 'USD', -100, 'manual', 'Manual (as-entered)', 1, -100, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZEQ', 2026, 2, 'ZZ1000', '', '', 'base', 'USD', 100, 'manual', 'Manual (as-entered)', 1, 100, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZEQ', 2026, 2, 'ZZ4000', '', '', 'base', 'USD', -100, 'manual', 'Manual (as-entered)', 1, -100, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZEQ', 2026, 3, 'ZZ1000', '', '', 'base', 'USD', 100, 'manual', 'Manual (as-entered)', 1, 100, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZEQ', 2026, 3, 'ZZ4000', '', '', 'base', 'USD', -100, 'manual', 'Manual (as-entered)', 1, -100, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZEQ', 2026, 1, 'ZZ1000', '', '', 'board', 'USD', 40, 'manual', 'Manual (as-entered)', 1, 40, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZEQ', 2026, 1, 'ZZ4000', '', '', 'board', 'USD', -40, 'manual', 'Manual (as-entered)', 1, -40, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZEQ', 2026, 2, 'ZZ1000', '', '', 'board', 'USD', 40, 'manual', 'Manual (as-entered)', 1, 40, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZEQ', 2026, 2, 'ZZ4000', '', '', 'board', 'USD', -40, 'manual', 'Manual (as-entered)', 1, -40, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZEQ', 2026, 3, 'ZZ1000', '', '', 'board', 'USD', 40, 'manual', 'Manual (as-entered)', 1, 40, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZEQ', 2026, 3, 'ZZ4000', '', '', 'board', 'USD', -40, 'manual', 'Manual (as-entered)', 1, -40, '');
