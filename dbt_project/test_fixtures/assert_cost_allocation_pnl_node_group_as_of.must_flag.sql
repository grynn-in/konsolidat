-- gate: expect assert_cost_allocation_pnl_node_group_as_of flag 1
-- konsol#657 review (MINOR 1): the group assertion can fail. The node table is seeded directly (test mode,
-- nothing rebuilt) with the six rows the fixture pnl_node_group_move.sql expects, plus the row a model
-- without the closure's valid_from / valid_to filter would write: ZZ_MG2 holding ZZ_ML's 100 in FY2026 P6,
-- a month before the leaf moved under it. 1 result: 'unexpected node'.
-- The tree row is seeded too: the test checks only where gold_reporting_hierarchy holds ZZH_MV (re-review m2).
-- tables epm_gold.gold_reporting_hierarchy, epm_gold.gold_cost_allocation_pnl_at_hierarchy_node
INSERT INTO epm_gold.gold_reporting_hierarchy
  (hierarchy_name, dimension, member_code, member_label, parent_member_code, is_group, hierarchy_level, path, is_default, member_effective_from, member_effective_to)
VALUES
  ('ZZH_MV', 'dim_cost_center', 'ZZ_MROOT', 'ZZ move root', '', 1, 1, 'ZZ_MROOT', 1, '2010-01-01', '2299-12-31');
INSERT INTO epm_gold.gold_cost_allocation_pnl_at_hierarchy_node
  (hierarchy_name, hierarchy_dimension, hierarchy_member_code, hierarchy_member_label, hierarchy_level, hierarchy_is_group, scenario_id, data_area_id, fiscal_year, fiscal_period, main_account, currency, allocation_dimension, booked_amount, allocated_amount, after_amount)
VALUES
  ('ZZH_MV', 'dim_cost_center', 'ZZ_ML', 'ZZ moving leaf', 3, 0, 'ZZSC', 'ZZE1', 2026, 6, 'ZZ6000', 'ZZC', 'dim_cost_center', 0, 100, 100),
  ('ZZH_MV', 'dim_cost_center', 'ZZ_MG1', 'ZZ group 1', 2, 1, 'ZZSC', 'ZZE1', 2026, 6, 'ZZ6000', 'ZZC', 'dim_cost_center', 0, 100, 100),
  ('ZZH_MV', 'dim_cost_center', 'ZZ_MROOT', 'ZZ move root', 1, 1, 'ZZSC', 'ZZE1', 2026, 6, 'ZZ6000', 'ZZC', 'dim_cost_center', 0, 100, 100),
  ('ZZH_MV', 'dim_cost_center', 'ZZ_MG2', 'ZZ group 2', 2, 1, 'ZZSC', 'ZZE1', 2026, 6, 'ZZ6000', 'ZZC', 'dim_cost_center', 0, 100, 100),
  ('ZZH_MV', 'dim_cost_center', 'ZZ_ML', 'ZZ moving leaf', 3, 0, 'ZZSC', 'ZZE1', 2026, 7, 'ZZ6000', 'ZZC', 'dim_cost_center', 0, 200, 200),
  ('ZZH_MV', 'dim_cost_center', 'ZZ_MG2', 'ZZ group 2', 2, 1, 'ZZSC', 'ZZE1', 2026, 7, 'ZZ6000', 'ZZC', 'dim_cost_center', 0, 200, 200),
  ('ZZH_MV', 'dim_cost_center', 'ZZ_MROOT', 'ZZ move root', 1, 1, 'ZZSC', 'ZZE1', 2026, 7, 'ZZ6000', 'ZZC', 'dim_cost_center', 0, 200, 200);
