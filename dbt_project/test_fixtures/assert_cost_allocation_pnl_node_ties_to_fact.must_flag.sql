-- gate: expect assert_cost_allocation_pnl_node_ties_to_fact flag 3
-- konsol#657 option A must-flag fixture: the tie-out can fail. The node table is seeded directly (test
-- mode, nothing rebuilt) with the number a model that joined on the member code alone would write, and
-- with a leaf missing and a leaf invented. Tree ZZH_CC over dim_cost_center: ZZCCG with leaves ZZSA and
-- ZZOP. Fact (ZZSC, ZZE1, FY2026 P1, ZZC): ZZSA 0/875/875 and ZZOP 0/525/525 on dim_cost_center, and a
-- department member also coded ZZSA, 0/300/300 on dim_department, all on ZZ6000.
--   ZZSA / ZZ6000   node after 1175 (875 + the other dimension's 300) for the fact's 875   1 row
--   ZZOP / ZZ6000   no node row for the fact's 525                                      1 row
--   ZZXX / ZZ6000   a node row for a leaf the fact never allocated to                   1 row
-- The group row ZZCCG is not compared (hierarchy_is_group = 1), so its wrong 9999 adds nothing.
-- The calendar declares FY2026 P1. gold_reporting_hierarchy holds the leaves' tranches.
-- tables epm_gold.gold_reporting_hierarchy, epm_gold.gold_cost_allocation_pnl, epm_gold.gold_cost_allocation_pnl_at_hierarchy_node
INSERT INTO epm_staging.fiscal_periods
  (fiscal_year, fiscal_period, period_code, period_label, period_type, start_date, end_date, quarter, status)
VALUES
  (2026, 1, 'FY2026-P01', 'Jan 2026', 'Regular', '2026-01-01', '2026-01-31', 'Q1', 'Open');
INSERT INTO epm_gold.gold_reporting_hierarchy
  (hierarchy_name, dimension, member_code, member_label, parent_member_code, is_group, hierarchy_level, path, is_default, member_effective_from, member_effective_to)
VALUES
  ('ZZH_CC', 'dim_cost_center', 'ZZCCG', 'ZZ cost centres', '', 1, 1, 'ZZCCG', 1, '2010-01-01', '2299-12-31'),
  ('ZZH_CC', 'dim_cost_center', 'ZZSA', 'ZZ Sales', 'ZZCCG', 0, 2, 'ZZCCG/ZZSA', 1, '2010-01-01', '2299-12-31'),
  ('ZZH_CC', 'dim_cost_center', 'ZZOP', 'ZZ Ops', 'ZZCCG', 0, 2, 'ZZCCG/ZZOP', 1, '2010-01-01', '2299-12-31');
INSERT INTO epm_gold.gold_cost_allocation_pnl (scenario_id, data_area_id, fiscal_year, fiscal_period, allocation_dimension, member, main_account, currency, booked, allocated, after, runs) VALUES
('ZZSC','ZZE1',2026,1,'dim_cost_center','ZZSA','ZZ6000','ZZC',0,875,875,['ZZEP']),
('ZZSC','ZZE1',2026,1,'dim_cost_center','ZZOP','ZZ6000','ZZC',0,525,525,['ZZEP']),
('ZZSC','ZZE1',2026,1,'dim_department','ZZSA','ZZ6000','ZZC',0,300,300,['ZZEQ']);
INSERT INTO epm_gold.gold_cost_allocation_pnl_at_hierarchy_node
  (hierarchy_name, hierarchy_dimension, hierarchy_member_code, hierarchy_member_label, hierarchy_level, hierarchy_is_group, scenario_id, data_area_id, fiscal_year, fiscal_period, main_account, currency, allocation_dimension, booked_amount, allocated_amount, after_amount)
VALUES
  ('ZZH_CC', 'dim_cost_center', 'ZZCCG', 'ZZ cost centres', 1, 1, 'ZZSC', 'ZZE1', 2026, 1, 'ZZ6000', 'ZZC', 'dim_cost_center', 0, 9999, 9999),
  ('ZZH_CC', 'dim_cost_center', 'ZZSA', 'ZZ Sales', 2, 0, 'ZZSC', 'ZZE1', 2026, 1, 'ZZ6000', 'ZZC', 'dim_cost_center', 0, 1175, 1175),
  ('ZZH_CC', 'dim_cost_center', 'ZZXX', 'ZZ nobody', 2, 0, 'ZZSC', 'ZZE1', 2026, 1, 'ZZ6000', 'ZZC', 'dim_cost_center', 0, 1, 1);
