-- konsol#657 review (MINOR 2): every allocation member is a leaf of the default tree, so nothing is reported.
-- Default hierarchy ZZH_CC over dim_cost_center holds leaves ZZSA and ZZOP (open tranches); the fact
-- (ZZSC, ZZE1, FY2026 P1) allocates on dim_cost_center to ZZSA and ZZOP only. A second slice on
-- dim_department (member ZZD1) has no default hierarchy on its dimension and is nobody's concern here.
-- Test mode: the gate creates gold_reporting_hierarchy and gold_cost_allocation_pnl empty from the live
-- DDL; the rows are seeded here.
-- tables epm_gold.gold_reporting_hierarchy, epm_gold.gold_cost_allocation_pnl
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
('ZZSC','ZZE1',2026,1,'dim_cost_center','ZZSA','ZZ4000','ZZC',-5000,0,-5000,[]),
('ZZSC','ZZE1',2026,1,'dim_department','ZZD1','ZZ6000','ZZC',300,-300,0,['ZZEQ']);
