-- gate: expect assert_variance_budget_matches_year flag 1
-- assert_variance_budget_matches_year: must FLAG 1. Same rows as the PASS fixture, plus one extra row in
-- gold_variance_analysis that pairs ZZ_B26 with ZZE1 FY2027, a year where ZZ_B26 has no budget line
-- (unbudgeted_year, one row in one model). The quarterly and ytd models stay correct.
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
  ('', 'ZZE2', 2026, 1, 'ZZ4000', -500, 'USD'),
  ('ZZ_B26', 'ZZE1', 2027, 1, 'ZZ4000', -300, 'USD');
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
