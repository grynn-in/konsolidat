-- gate: expect assert_cost_allocation_pnl_node_period_declared flag 1
-- konsol#657 review (MAJOR 1): the allocation-scope copy of the period pin can fail. The rollup inner-joins
-- the declared periods, so a row it builds is declared by construction; here the node table is seeded
-- directly (test mode, nothing rebuilt) with a leaf row in FY2026 P7 while the calendar declares FY2026 P1
-- only: 1 result, the (year, period) the calendar does not declare.
-- tables epm_gold.gold_cost_allocation_pnl_at_hierarchy_node
INSERT INTO epm_staging.fiscal_periods
  (fiscal_year, fiscal_period, period_code, period_label, period_type, start_date, end_date, quarter, status)
VALUES
  (2026, 1, 'FY2026-P01', 'Jan 2026', 'Regular', '2026-01-01', '2026-01-31', 'Q1', 'Open');
INSERT INTO epm_gold.gold_cost_allocation_pnl_at_hierarchy_node
  (hierarchy_name, hierarchy_dimension, hierarchy_member_code, hierarchy_member_label, hierarchy_level, hierarchy_is_group, scenario_id, data_area_id, fiscal_year, fiscal_period, main_account, currency, allocation_dimension, booked_amount, allocated_amount, after_amount)
VALUES
  ('ZZH_CC', 'dim_cost_center', 'ZZSA', 'ZZ Sales', 2, 0, 'ZZSC', 'ZZE1', 2026, 7, 'ZZ6000', 'ZZC', 'dim_cost_center', 0, 875, 875);
