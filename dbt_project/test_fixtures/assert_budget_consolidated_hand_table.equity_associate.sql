-- gate: build gold_budget_entity_ownership gold_consolidated_budget_tb gold_budget_ownership_exits gold_budget_equity_method gold_fully_consolidated_budget assert_budget_consolidated_hand_table assert_budget_consolidated_balances assert_budget_consolidated_grain_unique
-- gate: expect gold_fully_consolidated_budget built
-- gate: expect assert_budget_consolidated_hand_table pass
-- gate: expect assert_budget_consolidated_balances pass
-- gate: expect assert_budget_consolidated_grain_unique pass
-- konsol#660 B2, task T3 (HMD konsol#660 comment 7500860723; standing rule, 8 Dec 2026, NOT the product owner's
-- pick). Case C in the fully consolidated budget: the associate's pick-up is a layer of its own, 'equity_method'.
-- ZZRG (USD) holds ZZAS (EUR) 40% at 'equity' from 2020. Cycle ZZ-CY-EQ (Rate Set ZZBUD), FY2026 P1, layer base:
--   ZZ4000 -100 | ZZ5000 +40 (P&L, net -60) | ZZ1000 +60 (balance sheet: not part of the result).
-- ZZBUD EUR->USD Average 1.10, Closing 1.12; the actuals set ZZACT 1.00 (never read for a budget).
-- Hand values: EQ_INCOME -60 x 0.40 x 1.10 = -26.40 | EQ_INVEST +26.40, adjustment_type 'equity_method', and no
-- other row for the Cycle: an associate is not consolidated line by line. The two lines net to 0 per
-- consolidation, so assert_budget_consolidated_balances passes, and they are one row per grain key.
-- Red before T3: gold_fully_consolidated_budget does not read gold_budget_equity_method, so both lines are missing.
-- The model also reads these declared sources, empty here: epm_staging.historical_equity_rates,
-- epm_staging.consolidation_method_declarations.
CREATE TABLE IF NOT EXISTS epm_staging.business_disposals (name String, consolidation_group String, disposed_entity String, disposal_date Date, share_disposed_pct Float64, retained_interest_pct Float64, proceeds_currency String, total_proceeds Float64, ownership_period String, retained_interest_fair_value Float64 DEFAULT 0, retained_interest_currency String DEFAULT '', retained_interest_method String DEFAULT '', retained_ownership_period String DEFAULT '') ENGINE = MergeTree ORDER BY name;
INSERT INTO epm_silver.silver_main_accounts
  (main_account_id, account_name, account_type, account_type_name, is_pnl, is_balance_sheet, is_equity, fx_method, is_posting, is_retained_earnings, uses_historical_rate)
VALUES
  ('ZZ1000', 'ZZ cash', 'Asset', 'Asset', 0, 1, 0, 'closing', 1, 0, 0),
  ('ZZ4000', 'ZZ revenue', 'Revenue', 'Revenue', 1, 0, 0, 'average', 1, 0, 0),
  ('ZZ5000', 'ZZ cost of sales', 'Expense', 'Expense', 1, 0, 0, 'average', 1, 0, 0);
INSERT INTO epm_staging.fiscal_periods
  (fiscal_year, fiscal_period, period_code, period_label, period_type, start_date, end_date, quarter, status)
VALUES
  (2026, 1, 'FY2026-P01', 'Jan 2026', 'Regular', '2026-01-01', '2026-01-31', 'Q1', 'Open'),
  (2026, 2, 'FY2026-P02', 'Feb 2026', 'Regular', '2026-02-01', '2026-02-28', 'Q1', 'Open'),
  (2026, 3, 'FY2026-P03', 'Mar 2026', 'Regular', '2026-03-01', '2026-03-31', 'Q1', 'Open');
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
-- konsol#592: a CONSTANT set holds one Average and one Closing for the year, written per period.
INSERT INTO epm_staging.group_exchange_rates
  (to_currency, from_currency, fiscal_year, fiscal_period, rate_type, rate, document, rate_set)
VALUES
  ('USD', 'EUR', 2026, 1, 'Closing', 1.12, 'ZZ-GER-2026-BUD', 'ZZBUD'),
  ('USD', 'EUR', 2026, 1, 'Average', 1.10, 'ZZ-GER-2026-BUD', 'ZZBUD'),
  ('USD', 'EUR', 2026, 2, 'Closing', 1.12, 'ZZ-GER-2026-BUD', 'ZZBUD'),
  ('USD', 'EUR', 2026, 2, 'Average', 1.10, 'ZZ-GER-2026-BUD', 'ZZBUD'),
  ('USD', 'EUR', 2026, 3, 'Closing', 1.12, 'ZZ-GER-2026-BUD', 'ZZBUD'),
  ('USD', 'EUR', 2026, 3, 'Average', 1.10, 'ZZ-GER-2026-BUD', 'ZZBUD'),
  ('USD', 'EUR', 2026, 1, 'Closing', 1.00, 'ZZ-GER-2026-01', 'ZZACT'),
  ('USD', 'EUR', 2026, 1, 'Average', 1.00, 'ZZ-GER-2026-01', 'ZZACT'),
  ('USD', 'EUR', 2026, 2, 'Closing', 1.00, 'ZZ-GER-2026-02', 'ZZACT'),
  ('USD', 'EUR', 2026, 2, 'Average', 1.00, 'ZZ-GER-2026-02', 'ZZACT'),
  ('USD', 'EUR', 2026, 3, 'Closing', 1.00, 'ZZ-GER-2026-03', 'ZZACT'),
  ('USD', 'EUR', 2026, 3, 'Average', 1.00, 'ZZ-GER-2026-03', 'ZZACT');
-- konsol#348 S4-Q2 (a): the approved Cycle, with the Rate Set it declares (BUD-3).
INSERT INTO epm_staging.budget_cycles
  (name, scenario_id, fiscal_year, rate_set, as_of_date, horizon_periods)
VALUES
  ('ZZ-CY-EQ', 'ZZ_PLAN_2026', 2026, 'ZZBUD', '2025-12-31', 12);
-- The budget fact as gold_spread_budget builds it.
ALTER TABLE epm_gold.gold_spread_budget ADD COLUMN IF NOT EXISTS dim_cost_center String;
ALTER TABLE epm_gold.gold_spread_budget ADD COLUMN IF NOT EXISTS dim_department String;
INSERT INTO epm_silver.silver_entity_currencies
  (data_area_id, accounting_currency)
VALUES
  ('ZZAS', 'EUR');
INSERT INTO epm_gold.consolidation_groups
  (consolidation_group, data_area_id, entity_name, reporting_currency)
VALUES
  ('ZZRG', '', 'ZZ Group ZZRG', 'USD'),
  ('ZZRG', 'ZZAS', 'ZZ Associate ZZAS', 'USD');
INSERT INTO epm_staging.consolidation_ancestry
  (consolidation_group, data_area_id, link_group, link_data_area_id, link_depth, depth, path, path_id, link_owner_group, link_owner_data_area_id)
VALUES
  ('ZZRG', 'ZZAS', 'ZZRG', 'ZZAS', 1, 1, 'ZZRG/ZZAS', 'ZZRG/ZZAS', 'ZZRG', '');
INSERT INTO epm_staging.ownership_periods
  (consolidation_group, data_area_id, effective_date, end_date, ownership_pct, consolidation_method, owner_group, owner_data_area_id)
VALUES
  ('ZZRG', 'ZZAS', '2020-01-01', '2149-06-06', 40, 'equity', 'ZZRG', '');
INSERT INTO epm_gold.gold_spread_budget
  (scenario_id, cycle, data_area_id, fiscal_year, fiscal_period, main_account, dim_cost_center, dim_department, layer, currency, annual_amount, spread_profile_id, profile_name, period_weight, period_amount, submitted_by)
VALUES
  ('ZZ_PLAN_2026', 'ZZ-CY-EQ', 'ZZAS', 2026, 1, 'ZZ4000', '', '', 'base', 'EUR', -100, 'manual', 'Manual (as-entered)', 1, -100, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-EQ', 'ZZAS', 2026, 1, 'ZZ5000', '', '', 'base', 'EUR', 40, 'manual', 'Manual (as-entered)', 1, 40, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-EQ', 'ZZAS', 2026, 1, 'ZZ1000', '', '', 'base', 'EUR', 60, 'manual', 'Manual (as-entered)', 1, 60, '');
