-- konsolidat#310 K2.3 review round 2, finding 6: the step-to-equity exclusion for a retained disposal holds in every
-- group above the disposal's, not only its own. Top group ZZQG holds the sub-group ZZQS (a group node carrying entity
-- ZZQS, 100% full); ZZQS holds ZZQE 100% full to 2026-02-28. Business Disposal BD-ZZQS-ZZQE-2026-02-28, in group ZZQS,
-- sells 70% and keeps 30% at 'equity'; a successor period holds the 30% from 2026-03-01 (konsolidat#310 K2.2). In P3
-- ZZQE steps from full to equity in ZZQS and, through ZZQS's link, in ZZQG. The disposal journal derecognised it, so
-- neither is a 'step to equity' omission: no WARN row.
-- Red on b649b67: the exclusion was keyed on the disposal's own group, and ZZQG P3 warned 'step to equity' (WARN 1).
-- Seeded straight into the sources the test reads (test mode); gold_ownership_exits, gold_consolidated_trial_balance
-- and gold_consolidation_adjustments are created empty.
CREATE TABLE IF NOT EXISTS epm_staging.business_disposals (name String, consolidation_group String, disposed_entity String, disposal_date Date, share_disposed_pct Float64, retained_interest_pct Float64, proceeds_currency String, total_proceeds Float64, ownership_period String, retained_interest_fair_value Float64 DEFAULT 0, retained_interest_currency String DEFAULT '', retained_interest_method String DEFAULT '', retained_ownership_period String DEFAULT '') ENGINE = MergeTree ORDER BY name;
INSERT INTO epm_staging.consolidation_ancestry
  (consolidation_group, data_area_id, link_group, link_data_area_id, link_depth, depth, path, path_id, link_owner_group, link_owner_data_area_id)
VALUES
  ('ZZQG', 'ZZQS', 'ZZQS', 'ZZQS', 1, 1, 'ZZQG/ZZQS', 'ZZQG/ZZQS', 'ZZQG', ''),
  ('ZZQG', 'ZZQE', 'ZZQS', 'ZZQS', 1, 2, 'ZZQG/ZZQS/ZZQE', 'ZZQG/ZZQS/ZZQE', 'ZZQG', ''),
  ('ZZQG', 'ZZQE', 'ZZQS', 'ZZQE', 2, 2, 'ZZQG/ZZQS/ZZQE', 'ZZQG/ZZQS/ZZQE', 'ZZQS', 'ZZQS'),
  ('ZZQS', 'ZZQE', 'ZZQS', 'ZZQE', 1, 1, 'ZZQG/ZZQS/ZZQE', 'ZZQS/ZZQE', 'ZZQS', 'ZZQS');
INSERT INTO epm_staging.ownership_periods
  (consolidation_group, data_area_id, effective_date, end_date, ownership_pct, consolidation_method, owner_group, owner_data_area_id, is_disposal, disposal_date)
VALUES
  ('ZZQS', 'ZZQS', '2026-01-01', '2149-06-06', 100, 'full', 'ZZQG', '', 0, '9999-12-31'),
  ('ZZQS', 'ZZQE', '2026-01-01', '2026-02-28', 100, 'full', 'ZZQS', 'ZZQS', 1, '2026-02-28'),
  ('ZZQS', 'ZZQE', '2026-03-01', '2149-06-06', 30, 'equity', 'ZZQS', 'ZZQS', 0, '9999-12-31');
INSERT INTO epm_staging.fiscal_periods
  (fiscal_year, fiscal_period, period_code, period_label, period_type, start_date, end_date, quarter, status)
VALUES
  (2026, 1, 'FY2026-P01', 'Jan 2026', 'Regular', '2026-01-01', '2026-01-31', 'Q1', 'Open'),
  (2026, 2, 'FY2026-P02', 'Feb 2026', 'Regular', '2026-02-01', '2026-02-28', 'Q1', 'Open'),
  (2026, 3, 'FY2026-P03', 'Mar 2026', 'Regular', '2026-03-01', '2026-03-31', 'Q1', 'Open'),
  (2026, 4, 'FY2026-P04', 'Apr 2026', 'Regular', '2026-04-01', '2026-04-30', 'Q2', 'Open');
INSERT INTO epm_staging.business_disposals
  (name, consolidation_group, disposed_entity, disposal_date, share_disposed_pct, retained_interest_pct, proceeds_currency, total_proceeds, ownership_period, retained_interest_method, retained_interest_fair_value, retained_interest_currency, retained_ownership_period)
VALUES
  ('BD-ZZQS-ZZQE-2026-02-28', 'ZZQS', 'ZZQE', '2026-02-28', 70, 30, 'USD', 840, 'ZZ-OP-ZZQE', 'equity', 360, 'USD', 'ZZ-OP-ZZQE-2');
