-- gate: expect assert_budget_associate_has_rows flag 1 associate=ZZAS2
-- konsol#660 B2, task T6 (HMD: konsol#660 comment 7500860723, Q1 (a); standing rule, 8 Dec 2026, NOT the product owner's pick).
-- Test mode, seeded straight into the tables the test reads. Case E: an associate with no budget rows.
-- ZZRG holds ZZAS and ZZAS2 at 'equity' in the actuals ownership (gold_entity_ownership) at FY2026 P1. The only
-- approved Cycle, ZZ-CY-E1 (FY2026, as_of_date 2025-12-31: no declared period holds it, so the Cycle year's first
-- period, P1, is read), has budget rows for ZZAS.
-- ZZAS2 has none: the test flags it (one row, associate ZZAS2); ZZAS is not flagged.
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
  ('ZZRG', 'ZZAS2', 2026, 1, '2026-01-31', 1, 'ZZRG', 1, 0, 30, 30, 'equity');
INSERT INTO epm_gold.gold_spread_budget
  (scenario_id, cycle, data_area_id, fiscal_year, fiscal_period, main_account, layer, currency, annual_amount, spread_profile_id, profile_name, period_weight, period_amount, submitted_by)
VALUES
  ('ZZ_PLAN_2026', 'ZZ-CY-E1', 'ZZAS', 2026, 1, 'ZZ4000', 'base', 'EUR', -100, 'manual', 'Manual (as-entered)', 1, -100, '');
