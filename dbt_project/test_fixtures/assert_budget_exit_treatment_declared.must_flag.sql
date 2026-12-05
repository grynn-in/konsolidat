-- gate: build gold_budget_ownership_exits assert_budget_exit_treatment_declared
-- gate: expect assert_budget_exit_treatment_declared flag 5
-- konsol#552 step 1 (decision: Deepak Pai, 18 Nov 2026 C; build questions Q1, Q3, Q5 decided under the standing rule, 5 Dec 2026).
-- An exit event in a fiscal year with an approved Budget Cycle needs the group root to declare budget_exit_treatment = 'Follow ownership',
-- the exit account the exit kind needs, and (mid-period exit) a partial_period_treatment. Calendar-month FY2026 and FY2027; the only Cycle is FY2026.
-- Flagged (5): ZZA treatment blank; ZZB 'As approved, scope line' (not built); ZZC typo 'Follow owner'; ZZD Follow ownership, bare exit,
-- exit_gain_loss_account blank; ZZE Follow ownership with account, exit 2026-03-15 (mid-period), partial_period_treatment blank.
-- Not flagged: ZZF fully declared, mid-period exit, Pro-rate by days; ZZG full disposal on the last day of P6, Follow ownership,
-- disposal_gain_loss_account set (exit_gain_loss_account blank, not needed for a disposal); ZZH blank treatment but its exit is in FY2027, which has no approved Cycle.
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
  ('ZZA', '', 'ZZ ZZA', 'USD', 'Whole period', 'ZZ9100', '', ''),
  ('ZZB', '', 'ZZ ZZB', 'USD', 'Whole period', 'ZZ9100', '', 'As approved, scope line'),
  ('ZZC', '', 'ZZ ZZC', 'USD', 'Whole period', 'ZZ9100', '', 'Follow owner'),
  ('ZZD', '', 'ZZ ZZD', 'USD', 'Whole period', '', '', 'Follow ownership'),
  ('ZZE', '', 'ZZ ZZE', 'USD', '', 'ZZ9100', '', 'Follow ownership'),
  ('ZZF', '', 'ZZ ZZF', 'USD', 'Pro-rate by days', 'ZZ9100', '', 'Follow ownership'),
  ('ZZG', '', 'ZZ ZZG', 'USD', 'Whole period', '', 'ZZ9200', 'Follow ownership'),
  ('ZZH', '', 'ZZ ZZH', 'USD', '', '', '', '');
INSERT INTO epm_staging.consolidation_ancestry
  (consolidation_group, data_area_id, link_group, link_data_area_id, link_depth, depth, path, path_id, link_owner_group, link_owner_data_area_id)
VALUES
  ('ZZA', 'ZZA1', 'ZZA', 'ZZA1', 1, 1, 'ZZA/ZZA1', 'ZZA/ZZA1', 'ZZA', ''),
  ('ZZB', 'ZZB1', 'ZZB', 'ZZB1', 1, 1, 'ZZB/ZZB1', 'ZZB/ZZB1', 'ZZB', ''),
  ('ZZC', 'ZZC1', 'ZZC', 'ZZC1', 1, 1, 'ZZC/ZZC1', 'ZZC/ZZC1', 'ZZC', ''),
  ('ZZD', 'ZZD1', 'ZZD', 'ZZD1', 1, 1, 'ZZD/ZZD1', 'ZZD/ZZD1', 'ZZD', ''),
  ('ZZE', 'ZZE1', 'ZZE', 'ZZE1', 1, 1, 'ZZE/ZZE1', 'ZZE/ZZE1', 'ZZE', ''),
  ('ZZF', 'ZZF1', 'ZZF', 'ZZF1', 1, 1, 'ZZF/ZZF1', 'ZZF/ZZF1', 'ZZF', ''),
  ('ZZG', 'ZZG1', 'ZZG', 'ZZG1', 1, 1, 'ZZG/ZZG1', 'ZZG/ZZG1', 'ZZG', ''),
  ('ZZH', 'ZZH1', 'ZZH', 'ZZH1', 1, 1, 'ZZH/ZZH1', 'ZZH/ZZH1', 'ZZH', '');
INSERT INTO epm_staging.ownership_periods
  (consolidation_group, data_area_id, effective_date, end_date, ownership_pct, consolidation_method, owner_group, owner_data_area_id, is_disposal, disposal_date)
VALUES
  ('ZZA', 'ZZA1', '2020-01-01', '2026-03-31', 100, 'full', 'ZZA', '', 0, '9999-12-31'),
  ('ZZB', 'ZZB1', '2020-01-01', '2026-03-31', 100, 'full', 'ZZB', '', 0, '9999-12-31'),
  ('ZZC', 'ZZC1', '2020-01-01', '2026-03-31', 100, 'full', 'ZZC', '', 0, '9999-12-31'),
  ('ZZD', 'ZZD1', '2020-01-01', '2026-03-31', 100, 'full', 'ZZD', '', 0, '9999-12-31'),
  ('ZZE', 'ZZE1', '2020-01-01', '2026-03-15', 100, 'full', 'ZZE', '', 0, '9999-12-31'),
  ('ZZF', 'ZZF1', '2020-01-01', '2026-03-15', 100, 'full', 'ZZF', '', 0, '9999-12-31'),
  ('ZZG', 'ZZG1', '2020-01-01', '2026-06-30', 100, 'full', 'ZZG', '', 1, '2026-06-30'),
  ('ZZH', 'ZZH1', '2020-01-01', '2027-03-31', 100, 'full', 'ZZH', '', 0, '9999-12-31');
INSERT INTO epm_staging.business_disposals
  (name, consolidation_group, disposed_entity, disposal_date, share_disposed_pct, retained_interest_pct, proceeds_currency, total_proceeds, ownership_period)
VALUES
  ('BD-ZZG-ZZG1-2026-06-30', 'ZZG', 'ZZG1', '2026-06-30', 100, 0, 'USD', 1000, 'ZZ-OP-ZZG1-1');
-- konsolidat#209 option B: the materiality floor is half a minor unit of the group's reporting currency (or
-- the amount's own), read from epm_gold.currencies; a currency with no row refuses the build.
INSERT INTO epm_gold.currencies
  (currency_code, currency_name, symbol, minor_unit)
VALUES
  ('USD', 'US Dollar', '$', 2);
