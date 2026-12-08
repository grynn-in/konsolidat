-- gate: expect assert_budget_rows_after_exit_named pass
-- konsol#660 B1, task T7, then konsol#660 B2, task T5 (HMD konsol#660 comment 7500860723; standing rule, 8 Dec 2026, NOT
-- the product owner's pick). An entity that a Business Disposal moved to 'equity' (a stake kept) is no longer dropped after
-- the step: the budget picks it up by the equity method (gold_budget_equity_method, read by gold_fully_consolidated_budget
-- as 'equity_method'), so its rows there are not lost and nothing is named. Was .must_flag (flag 1, reason held_at_equity)
-- under B1, which had no budget pick-up.
-- Test mode, seeded straight into the tables the test reads (see assert_budget_rows_after_exit_named.must_flag.sql). Only Cycle: FY2026.
--   ZZH  Follow ownership; ZZH1 full P1-P3, held at 'equity' P4-P6 (exit row P3, out P4, exit_kind 'disposal'); non-zero budget in P2, P5, P6
--        -> no row: P5 and P6 are live at 'equity'.
ALTER TABLE epm_gold.consolidation_groups ADD COLUMN IF NOT EXISTS budget_exit_treatment String DEFAULT '';
INSERT INTO epm_staging.budget_cycles
  (name, scenario_id, fiscal_year, rate_set, as_of_date, horizon_periods)
VALUES
  ('ZZ-CY-2026', 'ZZ_PLAN_2026', 2026, 'ZZBUD', '2026-01-01', 12);
INSERT INTO epm_gold.consolidation_groups
  (consolidation_group, data_area_id, entity_name, reporting_currency, budget_exit_treatment)
VALUES
  ('ZZH', '', 'ZZ ZZH', 'USD', 'Follow ownership');
INSERT INTO epm_gold.gold_budget_ownership_exits
  (consolidation_group, data_area_id, fiscal_year, fiscal_period, out_fiscal_year, out_fiscal_period, exit_kind)
VALUES
  ('ZZH', 'ZZH1', 2026, 3, 2026, 4, 'disposal');
INSERT INTO epm_gold.gold_budget_entity_ownership
  (consolidation_group, data_area_id, fiscal_year, fiscal_period, period_date, period_start_date, chain_depth, owner_group,
   has_complete_chain, outside_ownership_window, effective_ownership_pct, direct_ownership_pct, method_source, consolidation_method,
   path_count, direct_owner_count, has_partial_full_link)
VALUES
  ('ZZH', 'ZZH1', 2026, 1, '2026-01-31', '2026-01-01', 1, 'ZZH', 1, 0, 1.0, 1.0, 'link', 'full', 1, 1, 0),
  ('ZZH', 'ZZH1', 2026, 2, '2026-02-28', '2026-02-01', 1, 'ZZH', 1, 0, 1.0, 1.0, 'link', 'full', 1, 1, 0),
  ('ZZH', 'ZZH1', 2026, 3, '2026-03-31', '2026-03-01', 1, 'ZZH', 1, 0, 1.0, 1.0, 'link', 'full', 1, 1, 0),
  ('ZZH', 'ZZH1', 2026, 4, '2026-04-30', '2026-04-01', 1, 'ZZH', 1, 0, 0.3, 0.3, 'link', 'equity', 1, 1, 0),
  ('ZZH', 'ZZH1', 2026, 5, '2026-05-31', '2026-05-01', 1, 'ZZH', 1, 0, 0.3, 0.3, 'link', 'equity', 1, 1, 0),
  ('ZZH', 'ZZH1', 2026, 6, '2026-06-30', '2026-06-01', 1, 'ZZH', 1, 0, 0.3, 0.3, 'link', 'equity', 1, 1, 0);
INSERT INTO epm_gold.gold_spread_budget
  (scenario_id, cycle, data_area_id, fiscal_year, fiscal_period, main_account, layer, currency, annual_amount, spread_profile_id, profile_name, period_weight, period_amount, submitted_by)
VALUES
  ('ZZ_PLAN_2026', 'ZZ-CY-2026', 'ZZH1', 2026, 2, 'ZZ6000', 'base', 'USD', 100, 'manual', 'Manual (as-entered)', 1, 10, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-2026', 'ZZH1', 2026, 5, 'ZZ6000', 'base', 'USD', 100, 'manual', 'Manual (as-entered)', 1, 10, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-2026', 'ZZH1', 2026, 6, 'ZZ6000', 'base', 'USD', 100, 'manual', 'Manual (as-entered)', 1, 10, '');
