-- gate: expect assert_post_exit_pnl_carries_its_slices flag 5
-- konsolidat#652 review, finding 4: ownership exit line 106 inherits the slices of the P&L it removes.
-- Rows seeded straight into the relations the test reads, as a layer that posted line 106 blank would leave them.
-- ZZG (USD), root 'Pro-rate by days'. ZZE (full 100%) leaves when its only link ends on 2026-04-20, inside FY2026 P4 (1-30 Apr):
-- the exit period is P4 and 10/30 is removed. gold_consolidated_trial_balance ZZE P4: ZZ4000 Cr 1,800 on ZZ-CC1 and Cr 1,200
-- on ZZ-CC2, ZZ5000 Dr 1,500 on ZZ-CC1. Expected line 106: ZZ4000 ZZ-CC1 +600 / ZZ-CC2 +400, ZZ5000 ZZ-CC1 -500.
-- Seeded layer posts line 106 blank (ZZ4000 +1,000, ZZ5000 -500) beside the blank loss on ZZ4960 (-500, the journal's
-- gain_loss line; ZZ4960 is not a P&L account of ZZE in P4, so the test does not judge it). Five rows flag: ZZ4000 ZZ-CC1,
-- ZZ4000 ZZ-CC2, ZZ4000 blank, ZZ5000 ZZ-CC1, ZZ5000 blank.
ALTER TABLE epm_staging.consolidation_ancestry ADD COLUMN IF NOT EXISTS path_id String, ADD COLUMN IF NOT EXISTS link_owner_group String, ADD COLUMN IF NOT EXISTS link_owner_data_area_id String;
ALTER TABLE epm_staging.ownership_periods ADD COLUMN IF NOT EXISTS owner_group String, ADD COLUMN IF NOT EXISTS owner_data_area_id String, MODIFY ORDER BY (consolidation_group, data_area_id, effective_date, owner_group, owner_data_area_id);
ALTER TABLE epm_gold.consolidation_groups ADD COLUMN IF NOT EXISTS partial_period_treatment String DEFAULT '';
INSERT INTO epm_staging.fiscal_periods
  (fiscal_year, fiscal_period, period_code, period_label, period_type, start_date, end_date, quarter, status)
VALUES
  (2026, 3, 'FY2026-P03', 'Mar 2026', 'Regular', '2026-03-01', '2026-03-31', 'Q1', 'Open'),
  (2026, 4, 'FY2026-P04', 'Apr 2026', 'Regular', '2026-04-01', '2026-04-30', 'Q2', 'Open'),
  (2026, 5, 'FY2026-P05', 'May 2026', 'Regular', '2026-05-01', '2026-05-31', 'Q2', 'Open');
INSERT INTO epm_gold.consolidation_groups
  (consolidation_group, data_area_id, entity_name, reporting_currency, partial_period_treatment)
VALUES
  ('ZZG', '', 'ZZ Group', 'USD', 'Pro-rate by days'),
  ('ZZG', 'ZZE', 'ZZ Exits 20 April', 'USD', '');
INSERT INTO epm_staging.consolidation_ancestry
  (consolidation_group, data_area_id, link_group, link_data_area_id, link_depth, depth, path, path_id, link_owner_group, link_owner_data_area_id)
VALUES
  ('ZZG', 'ZZE', 'ZZG', 'ZZE', 1, 1, 'ZZG/ZZE', 'ZZG/ZZE', 'ZZG', '');
INSERT INTO epm_staging.ownership_periods
  (consolidation_group, data_area_id, effective_date, end_date, ownership_pct, consolidation_method, owner_group, owner_data_area_id)
VALUES
  ('ZZG', 'ZZE', '2020-01-01', '2026-04-20', 100, 'full', 'ZZG', '');
INSERT INTO epm_gold.gold_ownership_exits
  (consolidation_group, data_area_id, fiscal_year, fiscal_period, out_fiscal_year, out_fiscal_period, previous_fiscal_year, previous_fiscal_period, method_before, share_before, end_date)
VALUES
  ('ZZG', 'ZZE', 2026, 4, 2026, 5, 2026, 4, 'full', 1, '2026-04-20');
INSERT INTO epm_gold.gold_consolidated_trial_balance
  (consolidation_group, data_area_id, fiscal_year, fiscal_period, main_account, account_name, account_type_name, is_balance_sheet, is_pnl, is_equity, dim_cost_center, local_amount, accounting_currency, reporting_currency, ownership_pct, consolidation_method, group_amount)
VALUES
  ('ZZG', 'ZZE', 2026, 4, 'ZZ4000', 'ZZ revenue', 'Revenue', 0, 1, 0, 'ZZ-CC1', -1800, 'USD', 'USD', 100, 'full', -1800),
  ('ZZG', 'ZZE', 2026, 4, 'ZZ4000', 'ZZ revenue', 'Revenue', 0, 1, 0, 'ZZ-CC2', -1200, 'USD', 'USD', 100, 'full', -1200),
  ('ZZG', 'ZZE', 2026, 4, 'ZZ5000', 'ZZ cost', 'Expense', 0, 1, 0, 'ZZ-CC1', 1500, 'USD', 'USD', 100, 'full', 1500);
INSERT INTO epm_gold.gold_ownership_exit_journal
  (consolidation_group, data_area_id, fiscal_year, fiscal_period, main_account, account_name, adjustment_type, adjustment_amount, end_date, journal_id, line_no, account_role)
VALUES
  ('ZZG', 'ZZE', 2026, 4, 'ZZ4000', 'ZZ revenue', 'ownership_exit', 1000, '2026-04-20', 'EXIT_ZZG_ZZE_2026_4', 106, 'post_exit_pnl'),
  ('ZZG', 'ZZE', 2026, 4, 'ZZ5000', 'ZZ cost', 'ownership_exit', -500, '2026-04-20', 'EXIT_ZZG_ZZE_2026_4', 106, 'post_exit_pnl'),
  ('ZZG', 'ZZE', 2026, 4, 'ZZ4960', 'ZZ gain or loss on exit', 'ownership_exit', -500, '2026-04-20', 'EXIT_ZZG_ZZE_2026_4', 199, 'gain_loss');
INSERT INTO epm_gold.gold_fully_consolidated_tb
  (consolidation_group, data_area_id, fiscal_year, fiscal_period, main_account, account_name, dim_business_unit, dim_cost_center, dim_department, reporting_currency, amount, adjustment_type, journal_id)
VALUES
  ('ZZG', 'ZZE', 2026, 4, 'ZZ4000', 'ZZ revenue', '', '', '', '', 1000, 'ownership_exit', 'EXIT_ZZG_ZZE_2026_4'),
  ('ZZG', 'ZZE', 2026, 4, 'ZZ5000', 'ZZ cost', '', '', '', '', -500, 'ownership_exit', 'EXIT_ZZG_ZZE_2026_4'),
  ('ZZG', 'ZZE', 2026, 4, 'ZZ4960', 'ZZ gain or loss on exit', '', '', '', '', -500, 'ownership_exit', 'EXIT_ZZG_ZZE_2026_4');
