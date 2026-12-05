-- gate: build gold_cost_allocation_pnl_fact assert_cost_allocation_pnl_fact_matches_table
-- gate: expect gold_cost_allocation_pnl_fact built
-- gate: expect assert_cost_allocation_pnl_fact_matches_table pass
-- konsol#269 option E stage C built fixture: the fact view built over a seeded allocated P&L
-- table must hold its rows exactly. Three slices: ZZSC/ZZE1 2026 P1 on dim_cost_center (the
-- worked example, Unassigned '' included), ZZSC/ZZE1 2025 P12 on dim_department (so the member
-- lands on the department column and the cost centre column is NULL), and ZZSC/ZZE2 2026 P1 on
-- dim_business_unit, a dimension not In Budget: its member is '' in the table (the model's
-- multiIf falls through) and every dimension column of the fact is NULL. Years differ per
-- dimension so assert_cost_allocation_pnl_one_dimension_per_slice, which the build selects
-- too, has nothing to warn about. fixture_gate.py runs this fixture a second time at
-- `dimensions: []` (ZERO_DIM_FIXTURES): the view then has no dimension column and the test
-- compares NULL with NULL.
-- tables epm_gold.gold_cost_allocation_pnl
INSERT INTO epm_gold.gold_cost_allocation_pnl (scenario_id, data_area_id, fiscal_year, fiscal_period, allocation_dimension, member, main_account, currency, booked, allocated, after, runs) VALUES
('ZZSC','ZZE1',2026,1,'dim_cost_center','ZZIT','ZZ6000','ZZC',1000,-1000,0,['ZZEP']),
('ZZSC','ZZE1',2026,1,'dim_cost_center','ZZHR','ZZ6000','ZZC',400,-400,0,['ZZEP']),
('ZZSC','ZZE1',2026,1,'dim_cost_center','ZZSA','ZZ6000','ZZC',0,875,875,['ZZEP']),
('ZZSC','ZZE1',2026,1,'dim_cost_center','ZZOP','ZZ6000','ZZC',0,525,525,['ZZEP']),
('ZZSC','ZZE1',2026,1,'dim_cost_center','ZZSA','ZZ4000','ZZC',-5000,0,-5000,[]),
('ZZSC','ZZE1',2026,1,'dim_cost_center','','ZZ6000','ZZC',10,0,10,[]),
('ZZSC','ZZE1',2025,12,'dim_department','ZZD1','ZZ6000','ZZC',300,-300,0,['ZZEQ']),
('ZZSC','ZZE1',2025,12,'dim_department','ZZD2','ZZ6000','ZZC',0,300,300,['ZZEQ']),
('ZZSC','ZZE2',2026,1,'dim_business_unit','','ZZ6000','ZZC',700,0,700,[]);
