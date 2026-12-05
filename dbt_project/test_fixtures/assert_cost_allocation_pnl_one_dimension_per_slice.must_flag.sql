-- gate: expect assert_cost_allocation_pnl_one_dimension_per_slice flag 1
-- konsol#269 option E stage C must-flag fixture: ZZSC/ZZE1 2026 is allocated on dim_cost_center
-- in P1 and on dim_department in P2, so the fact holds the year's booked P&L once per dimension
-- (1,000 + 1,000 on the cost centre rows, 1,000 on the department rows: booked_total 3,000 where
-- the trial balance books 2,000). One row names the slice with both dimensions. ZZE2, on one
-- dimension, is not named.
-- tables epm_gold.gold_cost_allocation_pnl_fact
INSERT INTO epm_gold.gold_cost_allocation_pnl_fact (scenario_id, data_area_id, fiscal_year, fiscal_period, main_account, currency, allocation_dimension, runs, booked_amount, allocated_amount, after_amount) VALUES
('ZZSC','ZZE1',2026,1,'ZZ6000','ZZC','dim_cost_center',['ZZEP'],1000,-1000,0),
('ZZSC','ZZE1',2026,1,'ZZ6000','ZZC','dim_cost_center',['ZZEP'],0,1000,1000),
('ZZSC','ZZE1',2026,2,'ZZ6000','ZZC','dim_cost_center',[],1000,0,1000),
('ZZSC','ZZE1',2026,2,'ZZ6000','ZZC','dim_department',['ZZEQ'],1000,-1000,0),
('ZZSC','ZZE1',2026,2,'ZZ6000','ZZC','dim_department',['ZZEQ'],0,1000,1000),
('ZZSC','ZZE2',2026,1,'ZZ6000','ZZC','dim_department',['ZZER'],500,-500,0),
('ZZSC','ZZE2',2026,1,'ZZ6000','ZZC','dim_department',['ZZER'],0,500,500);
