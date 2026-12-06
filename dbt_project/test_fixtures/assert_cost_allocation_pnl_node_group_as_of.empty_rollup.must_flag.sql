-- gate: expect assert_cost_allocation_pnl_node_group_as_of flag 6
-- konsol#657 re-review (m2): the group assertion fails on a rollup that emits nothing for the fixture
-- tree. gold_reporting_hierarchy holds ZZH_MV (the fixture is loaded) and the node table is empty: all six
-- expected node rows are reported 'node missing'. Before the guard read the tree, an empty rollup passed.
-- tables epm_gold.gold_reporting_hierarchy, epm_gold.gold_cost_allocation_pnl_at_hierarchy_node
INSERT INTO epm_gold.gold_reporting_hierarchy
  (hierarchy_name, dimension, member_code, member_label, parent_member_code, is_group, hierarchy_level, path, is_default, member_effective_from, member_effective_to)
VALUES
  ('ZZH_MV', 'dim_cost_center', 'ZZ_MROOT', 'ZZ move root', '', 1, 1, 'ZZ_MROOT', 1, '2010-01-01', '2299-12-31');
