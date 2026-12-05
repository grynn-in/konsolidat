-- gate: expect assert_variance_covers_budget_scenarios flag 2
-- assert_variance_covers_budget_scenarios: must FLAG 2. Same rows as the PASS fixture, minus the gold_variance_quarterly
-- row: budget scenario ZZ_B26 has budget rows but no quarterly variance rows (one uncovered_scenario, plus one
-- actual_not_once for its missing actual grain). Analysis and ytd stay correct.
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
  ('ZZ_B26', 'ZZE1', 2026, 1, 'ZZ4000', -1200, 'USD');
INSERT INTO epm_gold.gold_variance_analysis
  (budget_scenario_id, data_area_id, fiscal_year, fiscal_period, main_account, actual_amount, currency)
VALUES ('ZZ_B26', 'ZZE1', 2026, 1, 'ZZ4000', -1000, 'USD');
INSERT INTO epm_gold.gold_variance_ytd
  (budget_scenario_id, data_area_id, fiscal_year, fiscal_period, main_account, ytd_actual, currency)
VALUES ('ZZ_B26', 'ZZE1', 2026, 1, 'ZZ4000', -1000, 'USD');
-- konsolidat#209 option B: the materiality floor is half a minor unit of the group's reporting currency (or
-- the amount's own), read from epm_gold.currencies; a currency with no row refuses the build.
INSERT INTO epm_gold.currencies
  (currency_code, currency_name, symbol, minor_unit)
VALUES
  ('USD', 'US Dollar', '$', 2);
