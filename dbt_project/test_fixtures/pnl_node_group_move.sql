-- gate: build gold_reporting_hierarchy gold_reporting_hierarchy_closure gold_cost_allocation_pnl_at_hierarchy_node assert_cost_allocation_pnl_node_group_as_of assert_cost_allocation_pnl_node_ties_to_fact
-- gate: expect gold_cost_allocation_pnl_at_hierarchy_node built
-- gate: expect assert_cost_allocation_pnl_node_group_as_of pass
-- gate: expect assert_cost_allocation_pnl_node_ties_to_fact pass
-- konsol#657 review (MINOR 1): a group node of the allocated P&L rollup follows the tree as it stood in each
-- period. Hierarchy ZZH_MV over dim_cost_center: ZZ_MROOT (group) holds ZZ_MG1 and ZZ_MG2 (groups); leaf
-- ZZ_ML is two dated tranches of one code, under ZZ_MG1 2010-01-01 .. 2026-06-30 and under ZZ_MG2 from
-- 2026-07-01 (a move mid-year). The calendar declares FY2026 P6 (June) and P7 (July). The fact (ZZSC, ZZE1,
-- ZZ6000, ZZC) holds ZZ_ML after 100 in P6 and 200 in P7.
-- gold_cost_allocation_pnl_at_hierarchy_node must hold: P6 ZZ_ML 100, ZZ_MG1 100, ZZ_MROOT 100 and no
-- ZZ_MG2; P7 ZZ_ML 200, ZZ_MG2 200, ZZ_MROOT 200 and no ZZ_MG1 (assert_cost_allocation_pnl_node_group_as_of).
-- A model without the closure's valid_from / valid_to filter rolls P6 to ZZ_MG2 and P7 to ZZ_MG1 as well,
-- and the assertion names both.
-- The live staging table may predate the two tranche columns: add them first.
ALTER TABLE epm_staging.reporting_hierarchies ADD COLUMN IF NOT EXISTS member_effective_from Date32 DEFAULT '1900-01-01';
ALTER TABLE epm_staging.reporting_hierarchies ADD COLUMN IF NOT EXISTS member_effective_to Date32 DEFAULT '2299-12-31';
ALTER TABLE epm_staging.reporting_hierarchies MODIFY COLUMN member_effective_from Date32 DEFAULT '1900-01-01';
ALTER TABLE epm_staging.reporting_hierarchies MODIFY COLUMN member_effective_to Date32 DEFAULT '2299-12-31';
INSERT INTO epm_staging.fiscal_periods
  (fiscal_year, fiscal_period, period_code, period_label, period_type, start_date, end_date, quarter, status)
VALUES
  (2026, 6, 'FY2026-P06', 'Jun 2026', 'Regular', '2026-06-01', '2026-06-30', 'Q2', 'Open'),
  (2026, 7, 'FY2026-P07', 'Jul 2026', 'Regular', '2026-07-01', '2026-07-31', 'Q3', 'Open');
INSERT INTO epm_staging.reporting_hierarchies
  (hierarchy_name, dimension, member_code, member_label, parent_member_code, is_group, hierarchy_level, path, effective_from, effective_to, is_default, status, member_effective_from, member_effective_to)
VALUES
  ('ZZH_MV', 'dim_cost_center', 'ZZ_MROOT', 'ZZ move root', '', 1, 1, 'ZZ_MROOT', '', '', 1, 'Published', '2010-01-01', '2299-12-31'),
  ('ZZH_MV', 'dim_cost_center', 'ZZ_MG1', 'ZZ group 1', 'ZZ_MROOT', 1, 2, 'ZZ_MROOT/ZZ_MG1', '', '', 1, 'Published', '2010-01-01', '2299-12-31'),
  ('ZZH_MV', 'dim_cost_center', 'ZZ_MG2', 'ZZ group 2', 'ZZ_MROOT', 1, 2, 'ZZ_MROOT/ZZ_MG2', '', '', 1, 'Published', '2010-01-01', '2299-12-31'),
  ('ZZH_MV', 'dim_cost_center', 'ZZ_ML', 'ZZ moving leaf', 'ZZ_MG1', 0, 3, 'ZZ_MROOT/ZZ_MG1/ZZ_ML', '', '', 1, 'Published', '2010-01-01', '2026-06-30'),
  ('ZZH_MV', 'dim_cost_center', 'ZZ_ML', 'ZZ moving leaf', 'ZZ_MG2', 0, 3, 'ZZ_MROOT/ZZ_MG2/ZZ_ML', '', '', 1, 'Published', '2026-07-01', '2299-12-31');
INSERT INTO epm_gold.gold_cost_allocation_pnl (scenario_id, data_area_id, fiscal_year, fiscal_period, allocation_dimension, member, main_account, currency, booked, allocated, after, runs) VALUES
('ZZSC','ZZE1',2026,6,'dim_cost_center','ZZ_ML','ZZ6000','ZZC',0,100,100,['ZZEP']),
('ZZSC','ZZE1',2026,7,'dim_cost_center','ZZ_ML','ZZ6000','ZZC',0,200,200,['ZZEP']);
