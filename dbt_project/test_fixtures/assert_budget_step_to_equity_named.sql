-- gate: expect assert_budget_step_to_equity_named pass
-- konsol#552 step 1, finding 2 (follow-up konsol#660). Clean companion: no step from full or proportional to equity inside an approved Cycle's year, so nothing is named. Seeded into the ownership sources (see the must_flag fixture).
--   ZZC  full to none; ZZD  equity to full; ZZE  full throughout; ZZF  full to equity in FY2027 (no Cycle); ZZG  full to equity while its chain is incomplete (the middle link ends before the step).
INSERT INTO epm_staging.budget_cycles
  (name, scenario_id, fiscal_year, rate_set, as_of_date, horizon_periods)
VALUES
  ('ZZ-CY-2026', 'ZZ_PLAN_2026', 2026, 'ZZBUD', '2026-01-01', 12);
INSERT INTO epm_staging.fiscal_periods
  (fiscal_year, fiscal_period, period_code, period_label, period_type, start_date, end_date, quarter, status)
VALUES
  (2026, 1, 'FY2026-P01', '2026-01-01', 'Regular', '2026-01-01', '2026-01-31', 'Q1', 'Open'),
  (2026, 2, 'FY2026-P02', '2026-02-01', 'Regular', '2026-02-01', '2026-02-28', 'Q1', 'Open'),
  (2026, 3, 'FY2026-P03', '2026-03-01', 'Regular', '2026-03-01', '2026-03-31', 'Q1', 'Open'),
  (2026, 4, 'FY2026-P04', '2026-04-01', 'Regular', '2026-04-01', '2026-04-30', 'Q2', 'Open'),
  (2026, 5, 'FY2026-P05', '2026-05-01', 'Regular', '2026-05-01', '2026-05-31', 'Q2', 'Open'),
  (2026, 6, 'FY2026-P06', '2026-06-01', 'Regular', '2026-06-01', '2026-06-30', 'Q2', 'Open'),
  (2027, 1, 'FY2027-P01', '2027-01-01', 'Regular', '2027-01-01', '2027-01-31', 'Q1', 'Open'),
  (2027, 2, 'FY2027-P02', '2027-02-01', 'Regular', '2027-02-01', '2027-02-28', 'Q1', 'Open'),
  (2027, 3, 'FY2027-P03', '2027-03-01', 'Regular', '2027-03-01', '2027-03-31', 'Q1', 'Open'),
  (2027, 4, 'FY2027-P04', '2027-04-01', 'Regular', '2027-04-01', '2027-04-30', 'Q2', 'Open'),
  (2027, 5, 'FY2027-P05', '2027-05-01', 'Regular', '2027-05-01', '2027-05-31', 'Q2', 'Open'),
  (2027, 6, 'FY2027-P06', '2027-06-01', 'Regular', '2027-06-01', '2027-06-30', 'Q2', 'Open');
INSERT INTO epm_staging.consolidation_ancestry
  (consolidation_group, data_area_id, link_group, link_data_area_id, link_depth, depth, path, path_id, link_owner_group, link_owner_data_area_id)
VALUES
  ('ZZC', 'ZZC1', 'ZZC', 'ZZC1', 1, 1, 'ZZC/ZZC1', 'ZZC/ZZC1', 'ZZC', ''),
  ('ZZD', 'ZZD1', 'ZZD', 'ZZD1', 1, 1, 'ZZD/ZZD1', 'ZZD/ZZD1', 'ZZD', ''),
  ('ZZE', 'ZZE1', 'ZZE', 'ZZE1', 1, 1, 'ZZE/ZZE1', 'ZZE/ZZE1', 'ZZE', ''),
  ('ZZF', 'ZZF1', 'ZZF', 'ZZF1', 1, 1, 'ZZF/ZZF1', 'ZZF/ZZF1', 'ZZF', ''),
  ('ZZG', 'ZZG1', 'ZZG', 'ZZGM', 1, 2, 'ZZG/ZZGM/ZZG1', 'ZZG/ZZGM/ZZG1', 'ZZG', ''),
  ('ZZG', 'ZZG1', 'ZZG', 'ZZG1', 2, 2, 'ZZG/ZZGM/ZZG1', 'ZZG/ZZGM/ZZG1', 'ZZG', 'ZZGM');
INSERT INTO epm_staging.ownership_periods
  (consolidation_group, data_area_id, effective_date, end_date, ownership_pct, consolidation_method, owner_group, owner_data_area_id, is_disposal, disposal_date)
VALUES
  ('ZZC', 'ZZC1', '2026-01-01', '2026-03-31', 100, 'full', 'ZZC', '', 0, '9999-12-31'),
  ('ZZC', 'ZZC1', '2026-04-01', '9999-12-31', 100, 'none', 'ZZC', '', 0, '9999-12-31'),
  ('ZZD', 'ZZD1', '2026-01-01', '2026-03-31', 100, 'equity', 'ZZD', '', 0, '9999-12-31'),
  ('ZZD', 'ZZD1', '2026-04-01', '9999-12-31', 100, 'full', 'ZZD', '', 0, '9999-12-31'),
  ('ZZE', 'ZZE1', '2026-01-01', '9999-12-31', 100, 'full', 'ZZE', '', 0, '9999-12-31'),
  ('ZZF', 'ZZF1', '2027-01-01', '2027-03-31', 100, 'full', 'ZZF', '', 0, '9999-12-31'),
  ('ZZF', 'ZZF1', '2027-04-01', '9999-12-31', 100, 'equity', 'ZZF', '', 0, '9999-12-31'),
  ('ZZG', 'ZZGM', '2026-01-01', '2026-03-31', 100, 'full', 'ZZG', '', 0, '9999-12-31'),
  ('ZZG', 'ZZG1', '2026-01-01', '2026-03-31', 100, 'full', 'ZZG', 'ZZGM', 0, '9999-12-31'),
  ('ZZG', 'ZZG1', '2026-04-01', '9999-12-31', 100, 'equity', 'ZZG', 'ZZGM', 0, '9999-12-31');
