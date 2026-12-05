-- gate: expect assert_budget_rows_after_exit_named flag 3
-- konsol#552 step 1 (decision: Deepak Pai, 18 Nov 2026 C; Q8 a decided under the standing rule, 5 Dec 2026).
-- Under 'Follow ownership', budget rows entered for an entity AFTER its exit are not consolidated (the core's inner join to
-- gold_budget_entity_ownership drops a period the entity is not live in). The test names them; a re-entry inside the Cycle year is named too.
-- Test mode, seeded straight into the tables the test reads: epm_gold.gold_budget_ownership_exits, epm_gold.gold_budget_entity_ownership,
-- epm_gold.gold_spread_budget, epm_gold.consolidation_groups, epm_staging.budget_cycles. The only Cycle is FY2026 (ZZ-CY-2026).
-- Flagged (3 rows):
--   ZZA  Follow ownership; ZZA1 live P1-P3, exit first period out P4; non-zero budget in P5 and P6 on layers base AND stretch -> 2 rows (one per layer).
--   ZZB  Follow ownership; ZZB1 live P1-P3, out P4, live again P8-P12; non-zero rows in P5 and P9 -> 1 row (P5 lost, re-entry reason).
-- Not flagged:
--   ZZC  Follow ownership; ZZC1 out P4, budget only in P1-P3 (and a ZERO row in P5).
--   ZZD  root treatment blank; ZZD1 out P4 with non-zero budget in P5.
--   ZZE  Follow ownership; ZZE1 out P4 with non-zero budget in P5, but in FY2027, which has no approved Cycle of its own (rows outside the Cycle's year).
ALTER TABLE epm_gold.consolidation_groups ADD COLUMN IF NOT EXISTS budget_exit_treatment String DEFAULT '';
INSERT INTO epm_staging.budget_cycles
  (name, scenario_id, fiscal_year, rate_set, as_of_date, horizon_periods)
VALUES
  ('ZZ-CY-2026', 'ZZ_PLAN_2026', 2026, 'ZZBUD', '2026-01-01', 12);
INSERT INTO epm_gold.consolidation_groups
  (consolidation_group, data_area_id, entity_name, reporting_currency, budget_exit_treatment)
VALUES
  ('ZZA', '', 'ZZ ZZA', 'USD', 'Follow ownership'),
  ('ZZB', '', 'ZZ ZZB', 'USD', 'Follow ownership'),
  ('ZZC', '', 'ZZ ZZC', 'USD', 'Follow ownership'),
  ('ZZD', '', 'ZZ ZZD', 'USD', ''),
  ('ZZE', '', 'ZZ ZZE', 'USD', 'Follow ownership');
INSERT INTO epm_gold.gold_budget_ownership_exits
  (consolidation_group, data_area_id, fiscal_year, fiscal_period, out_fiscal_year, out_fiscal_period, exit_kind)
VALUES
  ('ZZA', 'ZZA1', 2026, 3, 2026, 4, 'bare'),
  ('ZZB', 'ZZB1', 2026, 3, 2026, 4, 'bare'),
  ('ZZC', 'ZZC1', 2026, 3, 2026, 4, 'bare'),
  ('ZZD', 'ZZD1', 2026, 3, 2026, 4, 'bare'),
  ('ZZE', 'ZZE1', 2026, 3, 2026, 4, 'bare');
INSERT INTO epm_gold.gold_budget_entity_ownership
  (consolidation_group, data_area_id, fiscal_year, fiscal_period, period_date, period_start_date, chain_depth, owner_group,
   has_complete_chain, outside_ownership_window, effective_ownership_pct, direct_ownership_pct, method_source, consolidation_method,
   path_count, direct_owner_count, has_partial_full_link)
VALUES
  ('ZZA', 'ZZA1', 2026, 1, '2026-01-31', '2026-01-01', 1, 'ZZA', 1, 0, 1.0, 1.0, 'link', 'full', 1, 1, 0),
  ('ZZA', 'ZZA1', 2026, 2, '2026-02-28', '2026-02-01', 1, 'ZZA', 1, 0, 1.0, 1.0, 'link', 'full', 1, 1, 0),
  ('ZZA', 'ZZA1', 2026, 3, '2026-03-31', '2026-03-01', 1, 'ZZA', 1, 0, 1.0, 1.0, 'link', 'full', 1, 1, 0),
  ('ZZB', 'ZZB1', 2026, 1, '2026-01-31', '2026-01-01', 1, 'ZZB', 1, 0, 1.0, 1.0, 'link', 'full', 1, 1, 0),
  ('ZZB', 'ZZB1', 2026, 2, '2026-02-28', '2026-02-01', 1, 'ZZB', 1, 0, 1.0, 1.0, 'link', 'full', 1, 1, 0),
  ('ZZB', 'ZZB1', 2026, 3, '2026-03-31', '2026-03-01', 1, 'ZZB', 1, 0, 1.0, 1.0, 'link', 'full', 1, 1, 0),
  ('ZZB', 'ZZB1', 2026, 8, '2026-08-31', '2026-08-01', 1, 'ZZB', 1, 0, 1.0, 1.0, 'link', 'full', 1, 1, 0),
  ('ZZB', 'ZZB1', 2026, 9, '2026-09-30', '2026-09-01', 1, 'ZZB', 1, 0, 1.0, 1.0, 'link', 'full', 1, 1, 0),
  ('ZZB', 'ZZB1', 2026, 10, '2026-10-31', '2026-10-01', 1, 'ZZB', 1, 0, 1.0, 1.0, 'link', 'full', 1, 1, 0),
  ('ZZB', 'ZZB1', 2026, 11, '2026-11-30', '2026-11-01', 1, 'ZZB', 1, 0, 1.0, 1.0, 'link', 'full', 1, 1, 0),
  ('ZZB', 'ZZB1', 2026, 12, '2026-12-31', '2026-12-01', 1, 'ZZB', 1, 0, 1.0, 1.0, 'link', 'full', 1, 1, 0),
  ('ZZC', 'ZZC1', 2026, 1, '2026-01-31', '2026-01-01', 1, 'ZZC', 1, 0, 1.0, 1.0, 'link', 'full', 1, 1, 0),
  ('ZZC', 'ZZC1', 2026, 2, '2026-02-28', '2026-02-01', 1, 'ZZC', 1, 0, 1.0, 1.0, 'link', 'full', 1, 1, 0),
  ('ZZC', 'ZZC1', 2026, 3, '2026-03-31', '2026-03-01', 1, 'ZZC', 1, 0, 1.0, 1.0, 'link', 'full', 1, 1, 0),
  ('ZZD', 'ZZD1', 2026, 1, '2026-01-31', '2026-01-01', 1, 'ZZD', 1, 0, 1.0, 1.0, 'link', 'full', 1, 1, 0),
  ('ZZE', 'ZZE1', 2026, 1, '2026-01-31', '2026-01-01', 1, 'ZZE', 1, 0, 1.0, 1.0, 'link', 'full', 1, 1, 0);
INSERT INTO epm_gold.gold_spread_budget
  (scenario_id, cycle, data_area_id, fiscal_year, fiscal_period, main_account, layer, currency, annual_amount, spread_profile_id, profile_name, period_weight, period_amount, submitted_by)
VALUES
  ('ZZ_PLAN_2026', 'ZZ-CY-2026', 'ZZA1', 2026, 2, 'ZZ6000', 'base', 'USD', 100, 'manual', 'Manual (as-entered)', 1, 10, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-2026', 'ZZA1', 2026, 5, 'ZZ6000', 'base', 'USD', 100, 'manual', 'Manual (as-entered)', 1, 10, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-2026', 'ZZA1', 2026, 6, 'ZZ6000', 'base', 'USD', 100, 'manual', 'Manual (as-entered)', 1, 10, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-2026', 'ZZA1', 2026, 5, 'ZZ6000', 'stretch', 'USD', 100, 'manual', 'Manual (as-entered)', 1, 10, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-2026', 'ZZB1', 2026, 5, 'ZZ6000', 'base', 'USD', 100, 'manual', 'Manual (as-entered)', 1, 10, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-2026', 'ZZB1', 2026, 9, 'ZZ6000', 'base', 'USD', 100, 'manual', 'Manual (as-entered)', 1, 10, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-2026', 'ZZC1', 2026, 1, 'ZZ6000', 'base', 'USD', 100, 'manual', 'Manual (as-entered)', 1, 10, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-2026', 'ZZC1', 2026, 3, 'ZZ6000', 'base', 'USD', 100, 'manual', 'Manual (as-entered)', 1, 10, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-2026', 'ZZC1', 2026, 5, 'ZZ6000', 'base', 'USD', 0, 'manual', 'Manual (as-entered)', 1, 0, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-2026', 'ZZD1', 2026, 5, 'ZZ6000', 'base', 'USD', 100, 'manual', 'Manual (as-entered)', 1, 10, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-2026', 'ZZE1', 2027, 5, 'ZZ6000', 'base', 'USD', 100, 'manual', 'Manual (as-entered)', 1, 10, '');
