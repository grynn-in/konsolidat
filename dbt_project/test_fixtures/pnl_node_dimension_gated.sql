-- gate: build gold_reporting_hierarchy gold_reporting_hierarchy_closure gold_cost_allocation_pnl_at_hierarchy_node assert_cost_allocation_pnl_node_ties_to_fact assert_cost_allocation_pnl_node_columns assert_cost_allocation_pnl_node_period_declared
-- gate: expect gold_cost_allocation_pnl_at_hierarchy_node built
-- gate: expect assert_cost_allocation_pnl_node_ties_to_fact pass
-- gate: expect assert_cost_allocation_pnl_node_columns pass
-- gate: expect assert_cost_allocation_pnl_node_period_declared pass
-- konsol#657 option A built fixture: the allocated P&L rolls up to reporting hierarchy nodes, and a slice
-- allocated on another dimension stays off the node even when it shares the member code.
--
-- The worked example (konsol#269 stage C, cost-allocation.md), scenario ZZSC, entity ZZE1, FY2026 P1,
-- currency ZZC, allocated on dim_cost_center: IT 1000/-1000/0, HR 400/-400/0, Sales (ZZSA) 0/875/875 and
-- Ops (ZZOP) 0/525/525 on ZZ6000; Sales books -5000 on ZZ4000 (an account no run touches); an Unassigned
-- row ('') of 10 on ZZ6000 that reaches no node. Beside it, the same (scenario, entity, period) allocated
-- on dim_department holds a member ALSO coded ZZSA, 0/300/300 on ZZ6000, and ZZD2 300/-300/0.
--
-- Two trees: ZZH_CC over dim_cost_center (ZZCCG: ZZIT, ZZHR, ZZSA, ZZOP) and ZZH_DP over dim_department
-- (ZZDG: ZZSA, ZZD2). gold_cost_allocation_pnl_at_hierarchy_node must hold:
--   ZZH_CC / ZZSA / ZZ6000  after 875   (never 1175: the department slice's 300 is not this tree's)
--   ZZH_CC / ZZCCG / ZZ6000 booked 1400, allocated 0, after 1400 (the four leaves; conservation holds)
--   ZZH_CC / ZZSA / ZZ4000  after -5000
--   ZZH_DP / ZZSA / ZZ6000  after 300   (never 1175)
--   ZZH_DP / ZZDG / ZZ6000  booked 300, allocated 0, after 300
-- assert_cost_allocation_pnl_node_ties_to_fact compares the leaves of each tree with the fact rows of that
-- tree's dimension, so a model joining on the member code alone (1175 at ZZSA in both trees) fails it.
-- fixture_gate.py runs this fixture a second time at `dimensions: []` (ZERO_DIM_FIXTURES): the model then
-- has no dimension column and builds all the same.
--
-- The selector builds the two hierarchy models from the seeded epm_staging.reporting_hierarchies and the
-- node model from the seeded epm_gold.gold_cost_allocation_pnl (not rebuilt), then the test only.
-- The live staging table may predate the two tranche columns: add them first.
ALTER TABLE epm_staging.reporting_hierarchies ADD COLUMN IF NOT EXISTS member_effective_from Date32 DEFAULT '1900-01-01';
ALTER TABLE epm_staging.reporting_hierarchies ADD COLUMN IF NOT EXISTS member_effective_to Date32 DEFAULT '2299-12-31';
ALTER TABLE epm_staging.reporting_hierarchies MODIFY COLUMN member_effective_from Date32 DEFAULT '1900-01-01';
ALTER TABLE epm_staging.reporting_hierarchies MODIFY COLUMN member_effective_to Date32 DEFAULT '2299-12-31';
INSERT INTO epm_staging.fiscal_periods
  (fiscal_year, fiscal_period, period_code, period_label, period_type, start_date, end_date, quarter, status)
VALUES
  (2026, 1, 'FY2026-P01', 'Jan 2026', 'Regular', '2026-01-01', '2026-01-31', 'Q1', 'Open');
INSERT INTO epm_staging.reporting_hierarchies
  (hierarchy_name, dimension, member_code, member_label, parent_member_code, is_group, hierarchy_level, path, effective_from, effective_to, is_default, status, member_effective_from, member_effective_to)
VALUES
  ('ZZH_CC', 'dim_cost_center', 'ZZCCG', 'ZZ cost centres', '', 1, 1, 'ZZCCG', '', '', 1, 'Published', '2010-01-01', '2299-12-31'),
  ('ZZH_CC', 'dim_cost_center', 'ZZIT', 'ZZ IT', 'ZZCCG', 0, 2, 'ZZCCG/ZZIT', '', '', 1, 'Published', '2010-01-01', '2299-12-31'),
  ('ZZH_CC', 'dim_cost_center', 'ZZHR', 'ZZ HR', 'ZZCCG', 0, 2, 'ZZCCG/ZZHR', '', '', 1, 'Published', '2010-01-01', '2299-12-31'),
  ('ZZH_CC', 'dim_cost_center', 'ZZSA', 'ZZ Sales', 'ZZCCG', 0, 2, 'ZZCCG/ZZSA', '', '', 1, 'Published', '2010-01-01', '2299-12-31'),
  ('ZZH_CC', 'dim_cost_center', 'ZZOP', 'ZZ Ops', 'ZZCCG', 0, 2, 'ZZCCG/ZZOP', '', '', 1, 'Published', '2010-01-01', '2299-12-31'),
  ('ZZH_DP', 'dim_department', 'ZZDG', 'ZZ departments', '', 1, 1, 'ZZDG', '', '', 1, 'Published', '2010-01-01', '2299-12-31'),
  ('ZZH_DP', 'dim_department', 'ZZSA', 'ZZ Sales dept', 'ZZDG', 0, 2, 'ZZDG/ZZSA', '', '', 1, 'Published', '2010-01-01', '2299-12-31'),
  ('ZZH_DP', 'dim_department', 'ZZD2', 'ZZ dept 2', 'ZZDG', 0, 2, 'ZZDG/ZZD2', '', '', 1, 'Published', '2010-01-01', '2299-12-31');
INSERT INTO epm_gold.gold_cost_allocation_pnl (scenario_id, data_area_id, fiscal_year, fiscal_period, allocation_dimension, member, main_account, currency, booked, allocated, after, runs) VALUES
('ZZSC','ZZE1',2026,1,'dim_cost_center','ZZIT','ZZ6000','ZZC',1000,-1000,0,['ZZEP']),
('ZZSC','ZZE1',2026,1,'dim_cost_center','ZZHR','ZZ6000','ZZC',400,-400,0,['ZZEP']),
('ZZSC','ZZE1',2026,1,'dim_cost_center','ZZSA','ZZ6000','ZZC',0,875,875,['ZZEP']),
('ZZSC','ZZE1',2026,1,'dim_cost_center','ZZOP','ZZ6000','ZZC',0,525,525,['ZZEP']),
('ZZSC','ZZE1',2026,1,'dim_cost_center','ZZSA','ZZ4000','ZZC',-5000,0,-5000,[]),
('ZZSC','ZZE1',2026,1,'dim_cost_center','','ZZ6000','ZZC',10,0,10,[]),
('ZZSC','ZZE1',2026,1,'dim_department','ZZSA','ZZ6000','ZZC',0,300,300,['ZZEQ']),
('ZZSC','ZZE1',2026,1,'dim_department','ZZD2','ZZ6000','ZZC',300,-300,0,['ZZEQ']);
