-- gate: expect assert_cost_allocation_pnl_member_not_in_tree flag 3
-- konsol#657 review (MINOR 2): the report can fire. Default hierarchy ZZH_CC over dim_cost_center holds
-- leaves ZZSA and ZZOP; the fact (ZZSC, ZZE1, FY2026) allocates on dim_cost_center to:
--   ZZSA  P1   a leaf                                        not reported
--   ''    P1   the Unassigned member                         reported as 'Unassigned'
--   ZZXX  P1   a member no tree holds                        reported
--   ZZOLD P1   a leaf whose tranche ended 2025-12-31          reported: not a leaf IN THIS PERIOD
--   ZZD1  P1   on dim_department, which has no default tree  not reported (nobody's concern here)
-- 3 results, one per (member, period) the default tree does not hold.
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
  ('ZZH_CC', 'dim_cost_center', 'ZZOP', 'ZZ Ops', 'ZZCCG', 0, 2, 'ZZCCG/ZZOP', 1, '2010-01-01', '2299-12-31'),
  ('ZZH_CC', 'dim_cost_center', 'ZZOLD', 'ZZ ended', 'ZZCCG', 0, 2, 'ZZCCG/ZZOLD', 1, '2010-01-01', '2025-12-31');
INSERT INTO epm_gold.gold_cost_allocation_pnl (scenario_id, data_area_id, fiscal_year, fiscal_period, allocation_dimension, member, main_account, currency, booked, allocated, after, runs) VALUES
('ZZSC','ZZE1',2026,1,'dim_cost_center','ZZSA','ZZ6000','ZZC',0,875,875,['ZZEP']),
('ZZSC','ZZE1',2026,1,'dim_cost_center','','ZZ6000','ZZC',10,0,10,[]),
('ZZSC','ZZE1',2026,1,'dim_cost_center','ZZXX','ZZ6000','ZZC',0,5,5,['ZZEP']),
('ZZSC','ZZE1',2026,1,'dim_cost_center','ZZOLD','ZZ6000','ZZC',0,7,7,['ZZEP']),
('ZZSC','ZZE1',2026,1,'dim_department','ZZD1','ZZ6000','ZZC',300,-300,0,['ZZEQ']);
