-- gate: expect assert_budget_step_to_equity_named pass
-- konsol#552 step 1, finding 2 (follow-up konsol#660). Clean companion: no step from full or proportional to equity inside an approved Cycle's year, so nothing is named.
--   ZZC  full to none; ZZD  equity to full; ZZE  full throughout; ZZF  full to equity in FY2027 (no Cycle); ZZG  full to equity with an incomplete chain.
INSERT INTO epm_staging.budget_cycles
  (name, scenario_id, fiscal_year, rate_set, as_of_date, horizon_periods)
VALUES
  ('ZZ-CY-2026', 'ZZ_PLAN_2026', 2026, 'ZZBUD', '2026-01-01', 12);
INSERT INTO epm_gold.gold_budget_entity_ownership
  (consolidation_group, data_area_id, fiscal_year, fiscal_period, period_date, period_start_date, chain_depth, owner_group,
   has_complete_chain, outside_ownership_window, effective_ownership_pct, direct_ownership_pct, method_source, consolidation_method,
   path_count, direct_owner_count, has_partial_full_link)
VALUES
  ('ZZC', 'ZZC1', 2026, 1, '2026-01-31', '2026-01-01', 1, 'ZZC', 1, 0, 1.0, 1.0, 'link', 'full', 1, 1, 0),
  ('ZZC', 'ZZC1', 2026, 2, '2026-02-28', '2026-02-01', 1, 'ZZC', 1, 0, 1.0, 1.0, 'link', 'full', 1, 1, 0),
  ('ZZC', 'ZZC1', 2026, 3, '2026-03-31', '2026-03-01', 1, 'ZZC', 1, 0, 1.0, 1.0, 'link', 'full', 1, 1, 0),
  ('ZZC', 'ZZC1', 2026, 4, '2026-04-30', '2026-04-01', 1, 'ZZC', 1, 0, 1.0, 1.0, 'link', 'none', 1, 1, 0),
  ('ZZC', 'ZZC1', 2026, 5, '2026-05-31', '2026-05-01', 1, 'ZZC', 1, 0, 1.0, 1.0, 'link', 'none', 1, 1, 0),
  ('ZZC', 'ZZC1', 2026, 6, '2026-06-30', '2026-06-01', 1, 'ZZC', 1, 0, 1.0, 1.0, 'link', 'none', 1, 1, 0),
  ('ZZD', 'ZZD1', 2026, 1, '2026-01-31', '2026-01-01', 1, 'ZZD', 1, 0, 1.0, 1.0, 'link', 'equity', 1, 1, 0),
  ('ZZD', 'ZZD1', 2026, 2, '2026-02-28', '2026-02-01', 1, 'ZZD', 1, 0, 1.0, 1.0, 'link', 'equity', 1, 1, 0),
  ('ZZD', 'ZZD1', 2026, 3, '2026-03-31', '2026-03-01', 1, 'ZZD', 1, 0, 1.0, 1.0, 'link', 'equity', 1, 1, 0),
  ('ZZD', 'ZZD1', 2026, 4, '2026-04-30', '2026-04-01', 1, 'ZZD', 1, 0, 1.0, 1.0, 'link', 'full', 1, 1, 0),
  ('ZZD', 'ZZD1', 2026, 5, '2026-05-31', '2026-05-01', 1, 'ZZD', 1, 0, 1.0, 1.0, 'link', 'full', 1, 1, 0),
  ('ZZD', 'ZZD1', 2026, 6, '2026-06-30', '2026-06-01', 1, 'ZZD', 1, 0, 1.0, 1.0, 'link', 'full', 1, 1, 0),
  ('ZZE', 'ZZE1', 2026, 1, '2026-01-31', '2026-01-01', 1, 'ZZE', 1, 0, 1.0, 1.0, 'link', 'full', 1, 1, 0),
  ('ZZE', 'ZZE1', 2026, 2, '2026-02-28', '2026-02-01', 1, 'ZZE', 1, 0, 1.0, 1.0, 'link', 'full', 1, 1, 0),
  ('ZZE', 'ZZE1', 2026, 3, '2026-03-31', '2026-03-01', 1, 'ZZE', 1, 0, 1.0, 1.0, 'link', 'full', 1, 1, 0),
  ('ZZE', 'ZZE1', 2026, 4, '2026-04-30', '2026-04-01', 1, 'ZZE', 1, 0, 1.0, 1.0, 'link', 'full', 1, 1, 0),
  ('ZZE', 'ZZE1', 2026, 5, '2026-05-31', '2026-05-01', 1, 'ZZE', 1, 0, 1.0, 1.0, 'link', 'full', 1, 1, 0),
  ('ZZE', 'ZZE1', 2026, 6, '2026-06-30', '2026-06-01', 1, 'ZZE', 1, 0, 1.0, 1.0, 'link', 'full', 1, 1, 0),
  ('ZZF', 'ZZF1', 2027, 1, '2027-01-31', '2027-01-01', 1, 'ZZF', 1, 0, 1.0, 1.0, 'link', 'full', 1, 1, 0),
  ('ZZF', 'ZZF1', 2027, 2, '2027-02-28', '2027-02-01', 1, 'ZZF', 1, 0, 1.0, 1.0, 'link', 'full', 1, 1, 0),
  ('ZZF', 'ZZF1', 2027, 3, '2027-03-31', '2027-03-01', 1, 'ZZF', 1, 0, 1.0, 1.0, 'link', 'full', 1, 1, 0),
  ('ZZF', 'ZZF1', 2027, 4, '2027-04-30', '2027-04-01', 1, 'ZZF', 1, 0, 1.0, 1.0, 'link', 'equity', 1, 1, 0),
  ('ZZF', 'ZZF1', 2027, 5, '2027-05-31', '2027-05-01', 1, 'ZZF', 1, 0, 1.0, 1.0, 'link', 'equity', 1, 1, 0),
  ('ZZF', 'ZZF1', 2027, 6, '2027-06-30', '2027-06-01', 1, 'ZZF', 1, 0, 1.0, 1.0, 'link', 'equity', 1, 1, 0),
  ('ZZG', 'ZZG1', 2026, 1, '2026-01-31', '2026-01-01', 1, 'ZZG', 1, 0, 1.0, 1.0, 'link', 'full', 1, 1, 0),
  ('ZZG', 'ZZG1', 2026, 2, '2026-02-28', '2026-02-01', 1, 'ZZG', 1, 0, 1.0, 1.0, 'link', 'full', 1, 1, 0),
  ('ZZG', 'ZZG1', 2026, 3, '2026-03-31', '2026-03-01', 1, 'ZZG', 1, 0, 1.0, 1.0, 'link', 'full', 1, 1, 0),
  ('ZZG', 'ZZG1', 2026, 4, '2026-04-30', '2026-04-01', 1, 'ZZG', 0, 0, 1.0, 1.0, 'link', 'equity', 1, 1, 0),
  ('ZZG', 'ZZG1', 2026, 5, '2026-05-31', '2026-05-01', 1, 'ZZG', 0, 0, 1.0, 1.0, 'link', 'equity', 1, 1, 0),
  ('ZZG', 'ZZG1', 2026, 6, '2026-06-30', '2026-06-01', 1, 'ZZG', 0, 0, 1.0, 1.0, 'link', 'equity', 1, 1, 0);
