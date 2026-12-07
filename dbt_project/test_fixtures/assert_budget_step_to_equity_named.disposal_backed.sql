-- gate: build gold_budget_ownership_exits assert_budget_step_to_equity_named
-- gate: expect assert_budget_step_to_equity_named pass
-- konsol#660 B1, task T6. A step to equity that a Business Disposal backs is a budget exit event (T1, T2), so the WARN no longer
-- names it: the budget exit layer posts it. Built mode: gold_budget_ownership_exits is built from the sources below. The only Cycle is FY2026.
--   ZZP  ZZP1 full to 2026-03-15, its own Business Disposal that day keeps 30% at 'equity' from 2026-03-16 (E's own retained disposal).
--   ZZQ  ZZQE sold 2026-03-15 keeping 30% at 'equity'; its descendant ZZQD (100% full under ZZQE) steps to equity under it (an ancestor's retained disposal).
-- A plain method change with no disposal is still named: assert_budget_step_to_equity_named.must_flag.sql (flags 4).
CREATE TABLE IF NOT EXISTS epm_staging.business_disposals (name String, consolidation_group String, disposed_entity String, disposal_date Date, share_disposed_pct Float64, retained_interest_pct Float64, proceeds_currency String, total_proceeds Float64, ownership_period String, retained_interest_fair_value Float64 DEFAULT 0, retained_interest_currency String DEFAULT '', retained_interest_method String DEFAULT '', retained_ownership_period String DEFAULT '') ENGINE = MergeTree ORDER BY name;
INSERT INTO epm_staging.budget_cycles
  (name, scenario_id, fiscal_year, rate_set, as_of_date, horizon_periods)
VALUES
  ('ZZ-CY-2026', 'ZZ_PLAN_2026', 2026, 'ZZBUD', '2026-01-01', 12);
INSERT INTO epm_staging.fiscal_periods
  (fiscal_year, fiscal_period, period_code, period_label, period_type, start_date, end_date, quarter, status)
VALUES
  (2026, 1, 'FY2026-P01', 'Jan 2026', 'Regular', '2026-01-01', '2026-01-31', 'Q1', 'Open'),
  (2026, 2, 'FY2026-P02', 'Feb 2026', 'Regular', '2026-02-01', '2026-02-28', 'Q1', 'Open'),
  (2026, 3, 'FY2026-P03', 'Mar 2026', 'Regular', '2026-03-01', '2026-03-31', 'Q1', 'Open'),
  (2026, 4, 'FY2026-P04', 'Apr 2026', 'Regular', '2026-04-01', '2026-04-30', 'Q2', 'Open'),
  (2026, 5, 'FY2026-P05', 'May 2026', 'Regular', '2026-05-01', '2026-05-31', 'Q2', 'Open'),
  (2026, 6, 'FY2026-P06', 'Jun 2026', 'Regular', '2026-06-01', '2026-06-30', 'Q2', 'Open');
INSERT INTO epm_staging.consolidation_ancestry
  (consolidation_group, data_area_id, link_group, link_data_area_id, link_depth, depth, path, path_id, link_owner_group, link_owner_data_area_id)
VALUES
  ('ZZP', 'ZZP1', 'ZZP', 'ZZP1', 1, 1, 'ZZP/ZZP1', 'ZZP/ZZP1', 'ZZP', ''),
  ('ZZQ', 'ZZQE', 'ZZQ', 'ZZQE', 1, 1, 'ZZQ/ZZQE', 'ZZQ/ZZQE', 'ZZQ', ''),
  ('ZZQ', 'ZZQD', 'ZZQ', 'ZZQE', 1, 2, 'ZZQ/ZZQE/ZZQD', 'ZZQ/ZZQE/ZZQD', 'ZZQ', ''),
  ('ZZQ', 'ZZQD', 'ZZQ', 'ZZQD', 2, 2, 'ZZQ/ZZQE/ZZQD', 'ZZQ/ZZQE/ZZQD', 'ZZQ', 'ZZQE');
INSERT INTO epm_staging.ownership_periods
  (consolidation_group, data_area_id, effective_date, end_date, ownership_pct, consolidation_method, owner_group, owner_data_area_id, is_disposal, disposal_date)
VALUES
  ('ZZP', 'ZZP1', '2020-01-01', '2026-03-15', 100, 'full', 'ZZP', '', 1, '2026-03-15'),
  ('ZZP', 'ZZP1', '2026-03-16', '2149-06-06', 30, 'equity', 'ZZP', '', 0, '9999-12-31'),
  ('ZZQ', 'ZZQE', '2020-01-01', '2026-03-15', 100, 'full', 'ZZQ', '', 1, '2026-03-15'),
  ('ZZQ', 'ZZQE', '2026-03-16', '2149-06-06', 30, 'equity', 'ZZQ', '', 0, '9999-12-31'),
  ('ZZQ', 'ZZQD', '2020-01-01', '2149-06-06', 100, 'full', 'ZZQ', 'ZZQE', 0, '9999-12-31');
INSERT INTO epm_staging.business_disposals
  (name, consolidation_group, disposed_entity, disposal_date, share_disposed_pct, retained_interest_pct, proceeds_currency, total_proceeds, ownership_period, retained_interest_method, retained_interest_fair_value, retained_interest_currency, retained_ownership_period)
VALUES
  ('BD-ZZP-ZZP1-2026-03-15', 'ZZP', 'ZZP1', '2026-03-15', 70, 30, 'USD', 840, 'ZZ-OP-ZZP1', 'equity', 360, 'USD', 'ZZ-OP-ZZP1-2'),
  ('BD-ZZQ-ZZQE-2026-03-15', 'ZZQ', 'ZZQE', '2026-03-15', 70, 30, 'USD', 840, 'ZZ-OP-ZZQE', 'equity', 360, 'USD', 'ZZ-OP-ZZQE-2');
