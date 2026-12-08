-- gate: expect assert_budget_associate_has_rows flag 1 associate=ZZFL
-- konsol#660 B2 review (standing rule, 8 Dec 2026, NOT the product owner's pick). Pin, not a red: the test already names it.
-- Test mode, seeded straight into the tables the test reads. The only approved Cycle is ZZ-CY-E1 (FY2026, as_of_date
-- 2025-12-31: no declared period holds it, so the actuals ownership is read at the Cycle year's first period, P1).
-- ZZRG holds ZZAS (40%) and ZZFL (25%) at 'equity' (actuals and budget ownership, P1). ZZFL's only budget row is
-- ZZ4000 -0.03 in P1: a 25% share is 0.0075, at or below gold_budget_equity_method's 0.01 posting floor, so the model
-- has no row for it (seeded so). ZZAS has a pick-up and is not flagged.
CREATE TABLE IF NOT EXISTS epm_staging.business_disposals (name String, consolidation_group String, disposed_entity String, disposal_date Date, share_disposed_pct Float64, retained_interest_pct Float64, proceeds_currency String, total_proceeds Float64, ownership_period String, retained_interest_fair_value Float64 DEFAULT 0, retained_interest_currency String DEFAULT '', retained_interest_method String DEFAULT '', retained_ownership_period String DEFAULT '') ENGINE = MergeTree ORDER BY name;
INSERT INTO epm_staging.fiscal_periods
  (fiscal_year, fiscal_period, period_code, period_label, period_type, start_date, end_date, quarter, status)
VALUES
  (2026, 1, 'FY2026-P01', 'Jan 2026', 'Regular', '2026-01-01', '2026-01-31', 'Q1', 'Open'),
  (2026, 2, 'FY2026-P02', 'Feb 2026', 'Regular', '2026-02-01', '2026-02-28', 'Q1', 'Open');
INSERT INTO epm_staging.budget_cycles
  (name, scenario_id, fiscal_year, rate_set, as_of_date, horizon_periods)
VALUES
  ('ZZ-CY-E1', 'ZZ_PLAN_2026', 2026, 'ZZBUD', '2025-12-31', 12);
INSERT INTO epm_gold.gold_entity_ownership
  (consolidation_group, data_area_id, fiscal_year, fiscal_period, period_date, chain_depth, owner_group, has_complete_chain, outside_ownership_window, effective_ownership_pct, direct_ownership_pct, consolidation_method)
VALUES
  ('ZZRG', 'ZZAS', 2026, 1, '2026-01-31', 1, 'ZZRG', 1, 0, 40, 40, 'equity'),
  ('ZZRG', 'ZZFL', 2026, 1, '2026-01-31', 1, 'ZZRG', 1, 0, 25, 25, 'equity');
INSERT INTO epm_gold.gold_budget_entity_ownership
  (consolidation_group, data_area_id, fiscal_year, fiscal_period, period_date, period_start_date, chain_depth, owner_group,
   has_complete_chain, outside_ownership_window, effective_ownership_pct, direct_ownership_pct, method_source, consolidation_method,
   path_count, direct_owner_count, has_partial_full_link)
VALUES
  ('ZZRG', 'ZZAS', 2026, 1, '2026-01-31', '2026-01-01', 1, 'ZZRG', 1, 0, 0.4, 0.4, 'link', 'equity', 1, 1, 0),
  ('ZZRG', 'ZZFL', 2026, 1, '2026-01-31', '2026-01-01', 1, 'ZZRG', 1, 0, 0.25, 0.25, 'link', 'equity', 1, 1, 0);
INSERT INTO epm_gold.gold_spread_budget
  (scenario_id, cycle, data_area_id, fiscal_year, fiscal_period, main_account, layer, currency, annual_amount, spread_profile_id, profile_name, period_weight, period_amount, submitted_by)
VALUES
  ('ZZ_PLAN_2026', 'ZZ-CY-E1', 'ZZAS', 2026, 1, 'ZZ4000', 'base', 'EUR', -100, 'manual', 'Manual (as-entered)', 1, -100, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-E1', 'ZZFL', 2026, 1, 'ZZ4000', 'base', 'EUR', -0.03, 'manual', 'Manual (as-entered)', 1, -0.03, '');
INSERT INTO epm_gold.gold_budget_equity_method
  (consolidation_group, scenario_id, cycle, layer, data_area_id, fiscal_year, fiscal_period, main_account, reporting_currency, amount, adjustment_type)
VALUES
  ('ZZRG', 'ZZ_PLAN_2026', 'ZZ-CY-E1', 'base', 'ZZAS', 2026, 1, 'EQ_INCOME', 'USD', -40, 'equity_method'),
  ('ZZRG', 'ZZ_PLAN_2026', 'ZZ-CY-E1', 'base', 'ZZAS', 2026, 1, 'EQ_INVEST', 'USD', 40, 'equity_method');
