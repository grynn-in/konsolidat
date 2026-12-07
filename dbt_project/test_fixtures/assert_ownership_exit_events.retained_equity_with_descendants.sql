-- gate: expect assert_ownership_exit_events pass
-- konsolidat#310 K2.4d, fixture E (assert_disposal_hand_table.retained_equity_with_descendants.sql, its sources for the
-- exit events only): ZZRG holds ZZRA 100% full; ZZRA holds ZZRB 100% full. Business Disposal BD-ZZRG-ZZRA-2026-02-28
-- sells 70% of ZZRA and keeps 30% at 'equity' (fair value 420 USD); the successor holds the 30% from 2026-03-01.
-- EXPECT one event: ZZRB in FY2026 P2 (first period out P3, previous P2): from P3 the weakest link makes ZZRB 'equity',
-- live but no longer consolidated line by line, and nothing else reverses its balances. None for ZZRA: its own
-- disposal derecognises it. The test's hand table pins it (ZZRB's chain has an owner above it, outside the oracle).
-- Before K2.4d the macro had no event for ZZRB: one row, 'hand event the macro does not have'.
ALTER TABLE epm_staging.consolidation_ancestry ADD COLUMN IF NOT EXISTS path_id String, ADD COLUMN IF NOT EXISTS link_owner_group String, ADD COLUMN IF NOT EXISTS link_owner_data_area_id String;
ALTER TABLE epm_staging.ownership_periods ADD COLUMN IF NOT EXISTS owner_group String, ADD COLUMN IF NOT EXISTS owner_data_area_id String, MODIFY ORDER BY (consolidation_group, data_area_id, effective_date, owner_group, owner_data_area_id);
CREATE TABLE IF NOT EXISTS epm_staging.consolidation_method_declarations (consolidation_group String, data_area_id String, consolidation_method String, effective_date Date, end_date Date DEFAULT '9999-12-31', reason String, updated_at DateTime DEFAULT now()) ENGINE = ReplacingMergeTree(updated_at) ORDER BY (consolidation_group, data_area_id, effective_date);
CREATE TABLE IF NOT EXISTS epm_staging.business_disposals (name String, consolidation_group String, disposed_entity String, disposal_date Date, share_disposed_pct Float64, retained_interest_pct Float64, proceeds_currency String, total_proceeds Float64, ownership_period String, retained_interest_fair_value Float64 DEFAULT 0, retained_interest_currency String DEFAULT '', retained_interest_method String DEFAULT '', retained_ownership_period String DEFAULT '') ENGINE = MergeTree ORDER BY name;
INSERT INTO epm_staging.consolidation_ancestry
  (consolidation_group, data_area_id, link_group, link_data_area_id, link_depth, depth, path, path_id, link_owner_group, link_owner_data_area_id)
VALUES
  ('ZZRG', 'ZZRA', 'ZZRG', 'ZZRA', 1, 1, 'ZZRG/ZZRA', 'ZZRG/ZZRA', 'ZZRG', ''),
  ('ZZRG', 'ZZRB', 'ZZRG', 'ZZRA', 1, 2, 'ZZRG/ZZRA/ZZRB', 'ZZRG/ZZRA/ZZRB', 'ZZRG', ''),
  ('ZZRG', 'ZZRB', 'ZZRG', 'ZZRB', 2, 2, 'ZZRG/ZZRA/ZZRB', 'ZZRG/ZZRA/ZZRB', 'ZZRG', 'ZZRA');
INSERT INTO epm_staging.ownership_periods
  (consolidation_group, data_area_id, effective_date, end_date, ownership_pct, consolidation_method, owner_group, owner_data_area_id, is_disposal, disposal_date)
VALUES
  ('ZZRG', 'ZZRA', '2026-01-01', '2026-02-28', 100, 'full', 'ZZRG', '', 1, '2026-02-28'),
  ('ZZRG', 'ZZRA', '2026-03-01', '2149-06-06', 30, 'equity', 'ZZRG', '', 0, '9999-12-31'),
  ('ZZRG', 'ZZRB', '2026-01-01', '2149-06-06', 100, 'full', 'ZZRG', 'ZZRA', 0, '9999-12-31');
INSERT INTO epm_staging.fiscal_periods
  (fiscal_year, fiscal_period, period_code, period_label, period_type, start_date, end_date, quarter, status)
VALUES
  (2026, 1, 'FY2026-P01', 'Jan 2026', 'Regular', '2026-01-01', '2026-01-31', 'Q1', 'Open'),
  (2026, 2, 'FY2026-P02', 'Feb 2026', 'Regular', '2026-02-01', '2026-02-28', 'Q1', 'Open'),
  (2026, 3, 'FY2026-P03', 'Mar 2026', 'Regular', '2026-03-01', '2026-03-31', 'Q1', 'Open');
INSERT INTO epm_staging.business_disposals
  (name, consolidation_group, disposed_entity, disposal_date, share_disposed_pct, retained_interest_pct, proceeds_currency, total_proceeds, ownership_period, retained_interest_method, retained_interest_fair_value, retained_interest_currency, retained_ownership_period)
VALUES
  ('BD-ZZRG-ZZRA-2026-02-28', 'ZZRG', 'ZZRA', '2026-02-28', 70, 30, 'USD', 840, 'ZZ-OP-ZZRA-1', 'equity', 420, 'USD', 'ZZ-OP-ZZRA-2');
