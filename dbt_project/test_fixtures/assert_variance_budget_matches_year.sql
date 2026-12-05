-- assert_variance_budget_matches_year: must PASS. ZZE1 FY2026 is budgeted by active scenario ZZ_B26, so its
-- variance rows sit under ZZ_B26 and nowhere under ''. ZZE2 FY2026 has no budget line in any budget scenario, so
-- its actual (-500) comes out once under budget_scenario_id '' in all three variance models (analysis, quarterly,
-- ytd; the running total of one period equals the period amount). The models are seeded directly.
INSERT INTO epm_gold.scenario_definitions
  (scenario_id, scenario_name, scenario_type, is_active)
VALUES
  ('ACTUAL', 'Actual', 'actual', 1),
  ('ZZ_B26', 'ZZ budget 2026', 'budget', 1);
INSERT INTO epm_gold.gold_period_hierarchy
  (fiscal_period, period_label, fiscal_quarter, fiscal_half)
VALUES (1, 'P01', 'Q1', 'H1');
INSERT INTO epm_gold.gold_scenario_trial_balance
  (scenario_id, data_area_id, fiscal_year, fiscal_period, main_account, amount, currency)
VALUES
  ('ACTUAL', 'ZZE1', 2026, 1, 'ZZ4000', -1000, 'USD'),
  ('ZZ_B26', 'ZZE1', 2026, 1, 'ZZ4000', -1200, 'USD'),
  ('ACTUAL', 'ZZE2', 2026, 1, 'ZZ4000', -500, 'USD');
INSERT INTO epm_gold.gold_variance_analysis
  (budget_scenario_id, data_area_id, fiscal_year, fiscal_period, main_account, actual_amount, currency)
VALUES
  ('ZZ_B26', 'ZZE1', 2026, 1, 'ZZ4000', -1000, 'USD'),
  ('', 'ZZE2', 2026, 1, 'ZZ4000', -500, 'USD');
INSERT INTO epm_gold.gold_variance_quarterly
  (budget_scenario_id, data_area_id, fiscal_year, fiscal_quarter, main_account, actual_amount, currency)
VALUES
  ('ZZ_B26', 'ZZE1', 2026, 'Q1', 'ZZ4000', -1000, 'USD'),
  ('', 'ZZE2', 2026, 'Q1', 'ZZ4000', -500, 'USD');
INSERT INTO epm_gold.gold_variance_ytd
  (budget_scenario_id, data_area_id, fiscal_year, fiscal_period, main_account, ytd_actual, currency)
VALUES
  ('ZZ_B26', 'ZZE1', 2026, 1, 'ZZ4000', -1000, 'USD'),
  ('', 'ZZE2', 2026, 1, 'ZZ4000', -500, 'USD');
-- konsolidat#209 option B: the materiality floor is half a minor unit of the group's reporting currency (or
-- the amount's own), read from epm_gold.currencies; a currency with no row refuses the build.
INSERT INTO epm_gold.currencies
  (currency_code, currency_name, symbol, minor_unit)
VALUES
  ('USD', 'US Dollar', '$', 2);
