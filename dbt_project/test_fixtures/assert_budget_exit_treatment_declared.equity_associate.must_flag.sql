-- gate: build gold_budget_ownership_exits assert_budget_exit_treatment_declared
-- gate: expect assert_budget_exit_treatment_declared flag 2
-- konsol#660 B2 review, finding 1 (standing rule, 8 Dec 2026, NOT the product owner's pick). Since B2 an associate held
-- at equity carries EQ_INVEST in the budget (epm_gold.gold_budget_equity_method, seeded below), and its 'equity' exit
-- reverses it in gold_fully_consolidated_budget only under 'Follow ownership' with the exit kind's account. Undeclared,
-- the reversal does not post and EQ_INVEST stays on the balance sheet: the exit is judged like any other.
-- Calendar-month FY2026 and FY2027; the only Cycle is FY2026.
-- Flagged (2): ZZQ (ZZQ1 30% equity from 2020, ends 2026-03-15; EQ_INVEST P1-P2; nothing declared: rule 1);
--   ZZR (ZZR1 25% equity, ends 2026-03-31; EQ_INVEST P1 and P3; Follow ownership, exit_gain_loss_account blank: rule 2).
-- Rule 3 (mid-period) is not judged for an 'equity' exit: the budget cuts no equity P&L.
-- Red before the fix: an 'equity' exit was judged only after an earlier stake kept at 'equity', so 0 rows.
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
  ('ZZQ', '', 'ZZ ZZQ', 'USD', '', '', '', ''),
  ('ZZR', '', 'ZZ ZZR', 'USD', '', '', 'ZZ4970', 'Follow ownership');
INSERT INTO epm_staging.consolidation_ancestry
  (consolidation_group, data_area_id, link_group, link_data_area_id, link_depth, depth, path, path_id, link_owner_group, link_owner_data_area_id)
VALUES
  ('ZZQ', 'ZZQ1', 'ZZQ', 'ZZQ1', 1, 1, 'ZZQ/ZZQ1', 'ZZQ/ZZQ1', 'ZZQ', ''),
  ('ZZR', 'ZZR1', 'ZZR', 'ZZR1', 1, 1, 'ZZR/ZZR1', 'ZZR/ZZR1', 'ZZR', '');
INSERT INTO epm_staging.ownership_periods
  (consolidation_group, data_area_id, effective_date, end_date, ownership_pct, consolidation_method, owner_group, owner_data_area_id, is_disposal, disposal_date)
VALUES
  ('ZZQ', 'ZZQ1', '2020-01-01', '2026-03-15', 30, 'equity', 'ZZQ', '', 0, '9999-12-31'),
  ('ZZR', 'ZZR1', '2020-01-01', '2026-03-31', 25, 'equity', 'ZZR', '', 0, '9999-12-31');
-- The budget's pick-up, as gold_budget_equity_method builds it (EQ_INVEST is a debit for a profit).
INSERT INTO epm_gold.gold_budget_equity_method
  (consolidation_group, scenario_id, cycle, layer, data_area_id, fiscal_year, fiscal_period, main_account, reporting_currency, amount, adjustment_type)
VALUES
  ('ZZQ', 'ZZ_PLAN_2026', 'ZZ-CY-2026', 'base', 'ZZQ1', 2026, 1, 'EQ_INCOME', 'USD', -30, 'equity_method'),
  ('ZZQ', 'ZZ_PLAN_2026', 'ZZ-CY-2026', 'base', 'ZZQ1', 2026, 1, 'EQ_INVEST', 'USD', 30, 'equity_method'),
  ('ZZQ', 'ZZ_PLAN_2026', 'ZZ-CY-2026', 'base', 'ZZQ1', 2026, 2, 'EQ_INCOME', 'USD', -30, 'equity_method'),
  ('ZZQ', 'ZZ_PLAN_2026', 'ZZ-CY-2026', 'base', 'ZZQ1', 2026, 2, 'EQ_INVEST', 'USD', 30, 'equity_method'),
  ('ZZR', 'ZZ_PLAN_2026', 'ZZ-CY-2026', 'base', 'ZZR1', 2026, 1, 'EQ_INCOME', 'USD', -25, 'equity_method'),
  ('ZZR', 'ZZ_PLAN_2026', 'ZZ-CY-2026', 'base', 'ZZR1', 2026, 1, 'EQ_INVEST', 'USD', 25, 'equity_method'),
  ('ZZR', 'ZZ_PLAN_2026', 'ZZ-CY-2026', 'base', 'ZZR1', 2026, 3, 'EQ_INCOME', 'USD', -25, 'equity_method'),
  ('ZZR', 'ZZ_PLAN_2026', 'ZZ-CY-2026', 'base', 'ZZR1', 2026, 3, 'EQ_INVEST', 'USD', 25, 'equity_method');
