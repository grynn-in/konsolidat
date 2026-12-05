-- gate: expect assert_budget_step_to_equity_named flag 4
-- konsol#552 step 1, finding 2 (standing rule, 5 Dec 2026; follow-up konsol#660). A full or proportional entity whose method becomes equity inside an approved Cycle's year is named: the budget exit layer has no event for it, so what was carried is never derecognised.
-- Test mode, seeded into the SOURCES the test resolves ownership from (epm_staging.consolidation_ancestry, ownership_periods, fiscal_periods) and epm_staging.budget_cycles. The only Cycle is FY2026 (ZZ-CY-2026).
-- The step is read on the dense calendar, not on gold_budget_entity_ownership (only the periods with budget fact rows; seeded below for ZZH and ZZI to show the test ignores it).
-- Flagged (4 rows):
--   ZZA  ZZA1 full P1-P3, equity P4 on -> 1 row (P4).
--   ZZB  ZZB1 proportional P1-P2, equity P3 on -> 1 row (P3).
--   ZZH  ZZH1 full P1-P3, equity P4 on; budget rows only in P1-P3 (none after the step, as for an associate) -> 1 row (P4).
--   ZZI  ZZI1 full P1-P3, equity P4 on; budget rows in P1-P3 and P6 only (a gap) -> 1 row at the true step, P4, not P6.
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
  ('ZZA', 'ZZA1', 'ZZA', 'ZZA1', 1, 1, 'ZZA/ZZA1', 'ZZA/ZZA1', 'ZZA', ''),
  ('ZZB', 'ZZB1', 'ZZB', 'ZZB1', 1, 1, 'ZZB/ZZB1', 'ZZB/ZZB1', 'ZZB', ''),
  ('ZZH', 'ZZH1', 'ZZH', 'ZZH1', 1, 1, 'ZZH/ZZH1', 'ZZH/ZZH1', 'ZZH', ''),
  ('ZZI', 'ZZI1', 'ZZI', 'ZZI1', 1, 1, 'ZZI/ZZI1', 'ZZI/ZZI1', 'ZZI', '');
INSERT INTO epm_staging.ownership_periods
  (consolidation_group, data_area_id, effective_date, end_date, ownership_pct, consolidation_method, owner_group, owner_data_area_id, is_disposal, disposal_date)
VALUES
  ('ZZA', 'ZZA1', '2026-01-01', '2026-03-31', 100, 'full', 'ZZA', '', 0, '9999-12-31'),
  ('ZZA', 'ZZA1', '2026-04-01', '9999-12-31', 100, 'equity', 'ZZA', '', 0, '9999-12-31'),
  ('ZZB', 'ZZB1', '2026-01-01', '2026-02-28', 100, 'proportional', 'ZZB', '', 0, '9999-12-31'),
  ('ZZB', 'ZZB1', '2026-03-01', '9999-12-31', 100, 'equity', 'ZZB', '', 0, '9999-12-31'),
  ('ZZH', 'ZZH1', '2026-01-01', '2026-03-31', 100, 'full', 'ZZH', '', 0, '9999-12-31'),
  ('ZZH', 'ZZH1', '2026-04-01', '9999-12-31', 100, 'equity', 'ZZH', '', 0, '9999-12-31'),
  ('ZZI', 'ZZI1', '2026-01-01', '2026-03-31', 100, 'full', 'ZZI', '', 0, '9999-12-31'),
  ('ZZI', 'ZZI1', '2026-04-01', '9999-12-31', 100, 'equity', 'ZZI', '', 0, '9999-12-31');
INSERT INTO epm_gold.gold_budget_entity_ownership
  (consolidation_group, data_area_id, fiscal_year, fiscal_period, period_date, period_start_date, chain_depth, owner_group,
   has_complete_chain, outside_ownership_window, effective_ownership_pct, direct_ownership_pct, method_source, consolidation_method,
   path_count, direct_owner_count, has_partial_full_link)
VALUES
  ('ZZH', 'ZZH1', 2026, 1, '2026-01-31', '2026-01-01', 1, 'ZZH', 1, 0, 1.0, 1.0, 'link', 'full', 1, 1, 0),
  ('ZZH', 'ZZH1', 2026, 2, '2026-02-28', '2026-02-01', 1, 'ZZH', 1, 0, 1.0, 1.0, 'link', 'full', 1, 1, 0),
  ('ZZH', 'ZZH1', 2026, 3, '2026-03-31', '2026-03-01', 1, 'ZZH', 1, 0, 1.0, 1.0, 'link', 'full', 1, 1, 0),
  ('ZZI', 'ZZI1', 2026, 1, '2026-01-31', '2026-01-01', 1, 'ZZI', 1, 0, 1.0, 1.0, 'link', 'full', 1, 1, 0),
  ('ZZI', 'ZZI1', 2026, 2, '2026-02-28', '2026-02-01', 1, 'ZZI', 1, 0, 1.0, 1.0, 'link', 'full', 1, 1, 0),
  ('ZZI', 'ZZI1', 2026, 3, '2026-03-31', '2026-03-01', 1, 'ZZI', 1, 0, 1.0, 1.0, 'link', 'full', 1, 1, 0),
  ('ZZI', 'ZZI1', 2026, 6, '2026-06-30', '2026-06-01', 1, 'ZZI', 1, 0, 1.0, 1.0, 'link', 'equity', 1, 1, 0);
