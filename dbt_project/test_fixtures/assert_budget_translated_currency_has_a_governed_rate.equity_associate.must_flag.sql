-- gate: expect assert_budget_translated_currency_has_a_governed_rate flag 1 fp=7
-- konsol#660 B2, task T2 (HMD: konsol#660 comment 7500860723, F7; standing rule, 8 Dec 2026, NOT the product
-- owner's pick). gold_budget_equity_method translates an associate's budgeted result at the Average rate of the
-- Cycle's Rate Set, so budget_rate_gaps (the guard and this test) must key the associate's currency too, at the
-- Average rate only: an associate needs no Closing rate.
-- ZZAA (EUR) is held 40% at 'equity' in ZZG (USD). Cycle ZZ-CY-2026 (Rate Set ZZBUD) budgets ZZ4000 -100 for it in
-- FY2026 P6 and P7. ZZBUD holds an Average rate for P6 and nothing for P7 (no Closing rate in either period); the
-- actuals set ZZACT holds both. Must flag exactly 1 row: (ZZ_PLAN_2026, ZZ-CY-2026, ZZBUD, EUR, USD, 2026, 7,
-- 'missing'). P6 is not flagged: its Average rate is enough for an associate.
-- Red on d93f496: budget_rate_gaps keys line-consolidated entities only (consolidation_method not in
-- ('equity', 'none')), so it flags nothing.
-- Test mode: the test reads gold_spread_budget, silver_entity_currencies, silver_main_accounts and these sources,
-- seeded or empty: epm_gold.gold_budget_entity_ownership (seeded: the ownership the model consolidates on),
-- epm_staging.budget_cycles, epm_staging.fiscal_periods, epm_gold.consolidation_groups, epm_gold.currencies,
-- epm_staging.group_exchange_rates.
INSERT INTO epm_silver.silver_entity_currencies
  (data_area_id, accounting_currency)
VALUES
  ('ZZAA', 'EUR');
INSERT INTO epm_silver.silver_main_accounts
  (main_account_id, account_name, account_type, account_type_name, is_pnl, is_balance_sheet, is_equity, fx_method, is_posting, is_retained_earnings, uses_historical_rate)
VALUES
  ('ZZ4000', 'ZZ revenue', 'Revenue', 'Revenue', 1, 0, 0, 'average', 1, 0, 0);
INSERT INTO epm_gold.consolidation_groups
  (consolidation_group, data_area_id, entity_name, reporting_currency)
VALUES
  ('ZZG', '', 'ZZ Group', 'USD'),
  ('ZZG', 'ZZAA', 'ZZ Associate', 'USD');
INSERT INTO epm_staging.fiscal_periods
  (fiscal_year, fiscal_period, period_code, period_label, period_type, start_date, end_date, quarter, status)
VALUES
  (2026, 6, 'FY2026-P06', 'Jun 2026', 'Regular', '2026-06-01', '2026-06-30', 'Q2', 'Open'),
  (2026, 7, 'FY2026-P07', 'Jul 2026', 'Regular', '2026-07-01', '2026-07-31', 'Q3', 'Open');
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
-- The live rate table may predate konsol#348's rate_set: add it to the scratch clone first.
ALTER TABLE epm_staging.group_exchange_rates ADD COLUMN IF NOT EXISTS rate_set String;
-- The actuals set has P6 and P7; the budget's set has the P6 Average only.
INSERT INTO epm_staging.group_exchange_rates
  (to_currency, from_currency, fiscal_year, fiscal_period, rate_type, rate, document, rate_set)
VALUES
  ('USD', 'EUR', 2026, 6, 'Closing', 1.00, 'ZZ-GER-2026-06', 'ZZACT'),
  ('USD', 'EUR', 2026, 6, 'Average', 1.00, 'ZZ-GER-2026-06', 'ZZACT'),
  ('USD', 'EUR', 2026, 7, 'Closing', 1.00, 'ZZ-GER-2026-07', 'ZZACT'),
  ('USD', 'EUR', 2026, 7, 'Average', 1.00, 'ZZ-GER-2026-07', 'ZZACT'),
  ('USD', 'EUR', 2026, 6, 'Average', 1.10, 'ZZ-GER-2026-BUD', 'ZZBUD');
INSERT INTO epm_staging.budget_cycles
  (name, scenario_id, fiscal_year, rate_set, as_of_date, horizon_periods)
VALUES
  ('ZZ-CY-2026', 'ZZ_PLAN_2026', 2026, 'ZZBUD', '2026-05-31', 12);
ALTER TABLE epm_gold.gold_spread_budget ADD COLUMN IF NOT EXISTS dim_cost_center String;
ALTER TABLE epm_gold.gold_spread_budget ADD COLUMN IF NOT EXISTS dim_department String;
INSERT INTO epm_gold.gold_spread_budget
  (scenario_id, cycle, data_area_id, fiscal_year, fiscal_period, main_account, dim_cost_center, dim_department, layer, currency, annual_amount, spread_profile_id, profile_name, period_weight, period_amount, submitted_by)
VALUES
  ('ZZ_PLAN_2026', 'ZZ-CY-2026', 'ZZAA', 2026, 6, 'ZZ4000', '', '', 'base', 'EUR', -200, 'manual', 'Manual (as-entered)', 0.5, -100, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-2026', 'ZZAA', 2026, 7, 'ZZ4000', '', '', 'base', 'EUR', -200, 'manual', 'Manual (as-entered)', 0.5, -100, '');
-- konsolidat#369: the ownership the model consolidates on, as gold_budget_entity_ownership builds it.
INSERT INTO epm_gold.gold_budget_entity_ownership
  (consolidation_group, data_area_id, fiscal_year, fiscal_period, period_date, period_start_date, chain_depth, owner_group,
   has_complete_chain, outside_ownership_window, effective_ownership_pct, direct_ownership_pct, method_source, consolidation_method,
   path_count, direct_owner_count, has_partial_full_link)
VALUES
  ('ZZG', 'ZZAA', 2026, 6, '2026-06-30', '2026-06-01', 1, 'ZZG', 1, 0, 0.4, 0.4, 'link', 'equity', 1, 1, 0),
  ('ZZG', 'ZZAA', 2026, 7, '2026-07-31', '2026-07-01', 1, 'ZZG', 1, 0, 0.4, 0.4, 'link', 'equity', 1, 1, 0);
