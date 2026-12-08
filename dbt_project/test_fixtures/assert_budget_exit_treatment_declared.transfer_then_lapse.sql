-- gate: build gold_budget_ownership_exits assert_budget_exit_treatment_declared
-- gate: expect assert_budget_exit_treatment_declared pass
-- epm_gold.gold_budget_equity_method is named so the gate creates it, empty: no associate pick-up (konsol#660 B2).
-- konsolidat#652 review, finding 1: rule 3 (a mid-period exit needs a partial_period_treatment) reads the end that caused
-- the exit. An exit that no link end caused is not mid-period: the root ZZT declares Follow ownership and an exit account,
-- leaves partial_period_treatment blank, and is not flagged.
-- The graph (konsol#117): group ZZT holds ZZTA, ZZTB and ZZTC 100% (full). ZZTD is held 50% at equity by A and 50% by B,
-- eff 1.00 along two equity paths, so the method must be declared: ZZT declares full from 2020-01-01 to 2026-03-31.
-- On 11 Mar A's 50% moves to C (owner to owner): A's link row ends 2026-03-10, C's starts 2026-03-11. ZZTD stays
-- consolidated through March (paths B and C), and the declaration lapses from April, so the first period out (F) is
-- FY2026 P4. The only link end in the window is 10 Mar, and C picks that node up the next day: no link end caused the
-- exit, a lapse did. So there is no mid-period cut in P3, where ZZTD was consolidated all month.
-- RED before the fix: the exit's date was 10 Mar (max end_date in the window), not P3's last day, so rule 3 flagged ZZT.
ALTER TABLE epm_staging.consolidation_ancestry ADD COLUMN IF NOT EXISTS path_id String, ADD COLUMN IF NOT EXISTS link_owner_group String, ADD COLUMN IF NOT EXISTS link_owner_data_area_id String;
ALTER TABLE epm_staging.ownership_periods ADD COLUMN IF NOT EXISTS owner_group String, ADD COLUMN IF NOT EXISTS owner_data_area_id String, MODIFY ORDER BY (consolidation_group, data_area_id, effective_date, owner_group, owner_data_area_id);
CREATE TABLE IF NOT EXISTS epm_staging.consolidation_method_declarations (consolidation_group String, data_area_id String, consolidation_method String, effective_date Date, end_date Date DEFAULT '9999-12-31', reason String, updated_at DateTime DEFAULT now()) ENGINE = ReplacingMergeTree(updated_at) ORDER BY (consolidation_group, data_area_id, effective_date);
CREATE TABLE IF NOT EXISTS epm_staging.business_disposals (name String, consolidation_group String, disposed_entity String, disposal_date Date, share_disposed_pct Float64, retained_interest_pct Float64, proceeds_currency String, total_proceeds Float64, ownership_period String) ENGINE = MergeTree ORDER BY name;
ALTER TABLE epm_gold.consolidation_groups ADD COLUMN IF NOT EXISTS partial_period_treatment String DEFAULT '', ADD COLUMN IF NOT EXISTS exit_gain_loss_account String DEFAULT '', ADD COLUMN IF NOT EXISTS disposal_gain_loss_account String DEFAULT '', ADD COLUMN IF NOT EXISTS budget_exit_treatment String DEFAULT '';
INSERT INTO epm_staging.fiscal_periods
  (fiscal_year, fiscal_period, period_code, period_label, period_type, start_date, end_date, quarter, status)
VALUES
  (2026, 0, 'FY2026-P00', 'Opening 2026', 'Opening', '2026-01-01', '2026-01-01', 'Q1', 'Open'),
  (2026, 1, 'FY2026-P01', 'Jan 2026', 'Regular', '2026-01-01', '2026-01-31', 'Q1', 'Open'),
  (2026, 2, 'FY2026-P02', 'Feb 2026', 'Regular', '2026-02-01', '2026-02-28', 'Q1', 'Open'),
  (2026, 3, 'FY2026-P03', 'Mar 2026', 'Regular', '2026-03-01', '2026-03-31', 'Q1', 'Open'),
  (2026, 4, 'FY2026-P04', 'Apr 2026', 'Regular', '2026-04-01', '2026-04-30', 'Q2', 'Open'),
  (2026, 5, 'FY2026-P05', 'May 2026', 'Regular', '2026-05-01', '2026-05-31', 'Q2', 'Open'),
  (2026, 6, 'FY2026-P06', 'Jun 2026', 'Regular', '2026-06-01', '2026-06-30', 'Q2', 'Open'),
  (2026, 7, 'FY2026-P07', 'Jul 2026', 'Regular', '2026-07-01', '2026-07-31', 'Q3', 'Open'),
  (2026, 8, 'FY2026-P08', 'Aug 2026', 'Regular', '2026-08-01', '2026-08-31', 'Q3', 'Open'),
  (2026, 9, 'FY2026-P09', 'Sep 2026', 'Regular', '2026-09-01', '2026-09-30', 'Q3', 'Open'),
  (2026, 10, 'FY2026-P10', 'Oct 2026', 'Regular', '2026-10-01', '2026-10-31', 'Q4', 'Open'),
  (2026, 11, 'FY2026-P11', 'Nov 2026', 'Regular', '2026-11-01', '2026-11-30', 'Q4', 'Open'),
  (2026, 12, 'FY2026-P12', 'Dec 2026', 'Regular', '2026-12-01', '2026-12-31', 'Q4', 'Open'),
  (2026, 13, 'FY2026-P13', 'Closing 2026', 'Closing', '2026-12-31', '2026-12-31', 'Q4', 'Open'),
  (2026, 14, 'FY2026-P14', 'Adjustment 2026', 'Adjustment', '2026-12-31', '2026-12-31', 'Q4', 'Open'),
  (2027, 0, 'FY2027-P00', 'Opening 2027', 'Opening', '2027-01-01', '2027-01-01', 'Q1', 'Open'),
  (2027, 1, 'FY2027-P01', 'Jan 2027', 'Regular', '2027-01-01', '2027-01-31', 'Q1', 'Open'),
  (2027, 2, 'FY2027-P02', 'Feb 2027', 'Regular', '2027-02-01', '2027-02-28', 'Q1', 'Open'),
  (2027, 3, 'FY2027-P03', 'Mar 2027', 'Regular', '2027-03-01', '2027-03-31', 'Q1', 'Open'),
  (2027, 4, 'FY2027-P04', 'Apr 2027', 'Regular', '2027-04-01', '2027-04-30', 'Q2', 'Open'),
  (2027, 5, 'FY2027-P05', 'May 2027', 'Regular', '2027-05-01', '2027-05-31', 'Q2', 'Open'),
  (2027, 6, 'FY2027-P06', 'Jun 2027', 'Regular', '2027-06-01', '2027-06-30', 'Q2', 'Open'),
  (2027, 7, 'FY2027-P07', 'Jul 2027', 'Regular', '2027-07-01', '2027-07-31', 'Q3', 'Open'),
  (2027, 8, 'FY2027-P08', 'Aug 2027', 'Regular', '2027-08-01', '2027-08-31', 'Q3', 'Open'),
  (2027, 9, 'FY2027-P09', 'Sep 2027', 'Regular', '2027-09-01', '2027-09-30', 'Q3', 'Open'),
  (2027, 10, 'FY2027-P10', 'Oct 2027', 'Regular', '2027-10-01', '2027-10-31', 'Q4', 'Open'),
  (2027, 11, 'FY2027-P11', 'Nov 2027', 'Regular', '2027-11-01', '2027-11-30', 'Q4', 'Open'),
  (2027, 12, 'FY2027-P12', 'Dec 2027', 'Regular', '2027-12-01', '2027-12-31', 'Q4', 'Open'),
  (2027, 13, 'FY2027-P13', 'Closing 2027', 'Closing', '2027-12-31', '2027-12-31', 'Q4', 'Open'),
  (2027, 14, 'FY2027-P14', 'Adjustment 2027', 'Adjustment', '2027-12-31', '2027-12-31', 'Q4', 'Open');
INSERT INTO epm_staging.budget_cycles
  (name, scenario_id, fiscal_year, rate_set, as_of_date, horizon_periods)
VALUES
  ('ZZ-CY-2026', 'ZZ_PLAN_2026', 2026, 'ZZBUD', '2026-01-01', 12);
INSERT INTO epm_gold.consolidation_groups
  (consolidation_group, data_area_id, entity_name, reporting_currency, partial_period_treatment, exit_gain_loss_account, disposal_gain_loss_account, budget_exit_treatment)
VALUES
  ('ZZT', '', 'ZZ Transfer Group', 'USD', '', 'ZZ9100', '', 'Follow ownership');
INSERT INTO epm_staging.consolidation_ancestry
  (consolidation_group, data_area_id, link_group, link_data_area_id, link_depth, depth, path, path_id, link_owner_group, link_owner_data_area_id)
VALUES
  ('ZZT', 'ZZTA', 'ZZTA', 'ZZTA', 1, 1, 'ZZT/ZZTA', 'ZZT/ZZTA', 'ZZT', ''),
  ('ZZT', 'ZZTB', 'ZZTB', 'ZZTB', 1, 1, 'ZZT/ZZTB', 'ZZT/ZZTB', 'ZZT', ''),
  ('ZZT', 'ZZTC', 'ZZTC', 'ZZTC', 1, 1, 'ZZT/ZZTC', 'ZZT/ZZTC', 'ZZT', ''),
  ('ZZT', 'ZZTD', 'ZZTA', 'ZZTA', 1, 2, 'ZZT/ZZTA/ZZTD', 'ZZT/ZZTA/ZZTD', 'ZZT', ''),
  ('ZZT', 'ZZTD', 'ZZTA', 'ZZTD', 2, 2, 'ZZT/ZZTA/ZZTD', 'ZZT/ZZTA/ZZTD', 'ZZTA', 'ZZTA'),
  ('ZZT', 'ZZTD', 'ZZTB', 'ZZTB', 1, 2, 'ZZT/ZZTB/ZZTD', 'ZZT/ZZTB/ZZTD', 'ZZT', ''),
  ('ZZT', 'ZZTD', 'ZZTA', 'ZZTD', 2, 2, 'ZZT/ZZTB/ZZTD', 'ZZT/ZZTB/ZZTD', 'ZZTB', 'ZZTB'),
  ('ZZT', 'ZZTD', 'ZZTC', 'ZZTC', 1, 2, 'ZZT/ZZTC/ZZTD', 'ZZT/ZZTC/ZZTD', 'ZZT', ''),
  ('ZZT', 'ZZTD', 'ZZTA', 'ZZTD', 2, 2, 'ZZT/ZZTC/ZZTD', 'ZZT/ZZTC/ZZTD', 'ZZTC', 'ZZTC');
INSERT INTO epm_staging.ownership_periods
  (consolidation_group, data_area_id, effective_date, end_date, ownership_pct, consolidation_method, owner_group, owner_data_area_id, is_disposal, disposal_date)
VALUES
  ('ZZTA', 'ZZTA', '2020-01-01', '2149-06-06', 100, 'full', 'ZZT', '', 0, '9999-12-31'),
  ('ZZTB', 'ZZTB', '2020-01-01', '2149-06-06', 100, 'full', 'ZZT', '', 0, '9999-12-31'),
  ('ZZTC', 'ZZTC', '2020-01-01', '2149-06-06', 100, 'full', 'ZZT', '', 0, '9999-12-31'),
  ('ZZTA', 'ZZTD', '2020-01-01', '2026-03-10', 50, 'equity', 'ZZTA', 'ZZTA', 0, '9999-12-31'),
  ('ZZTA', 'ZZTD', '2026-03-11', '2149-06-06', 50, 'equity', 'ZZTC', 'ZZTC', 0, '9999-12-31'),
  ('ZZTA', 'ZZTD', '2020-01-01', '2149-06-06', 50, 'equity', 'ZZTB', 'ZZTB', 0, '9999-12-31');
INSERT INTO epm_staging.consolidation_method_declarations
  (consolidation_group, data_area_id, consolidation_method, effective_date, end_date, reason)
VALUES
  ('ZZT', 'ZZTD', 'full', '2020-01-01', '2026-03-31', 'ZZ fixture: ZZT controls ZZTD through two equity stakes until 31 Mar 2026');
