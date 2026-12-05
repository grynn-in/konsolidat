-- konsol#269 option E stage C clean fixture: every (scenario, entity, year) of the fact is
-- allocated on one dimension. ZZE1 is on dim_cost_center in 2026 and on dim_department in 2025
-- (a year may change dimension); ZZE2 is on dim_department in 2026 (an entity may differ from
-- another). No slice carries two, so nothing is named.
-- tables epm_gold.gold_cost_allocation_pnl_fact
INSERT INTO epm_gold.gold_cost_allocation_pnl_fact (scenario_id, data_area_id, fiscal_year, fiscal_period, main_account, currency, allocation_dimension, runs, booked_amount, allocated_amount, after_amount) VALUES
('ZZSC','ZZE1',2026,1,'ZZ6000','ZZC','dim_cost_center',['ZZEP'],1000,-1000,0),
('ZZSC','ZZE1',2026,1,'ZZ6000','ZZC','dim_cost_center',['ZZEP'],0,1000,1000),
('ZZSC','ZZE1',2026,2,'ZZ6000','ZZC','dim_cost_center',[],1000,0,1000),
('ZZSC','ZZE1',2025,12,'ZZ6000','ZZC','dim_department',['ZZEQ'],300,-300,0),
('ZZSC','ZZE1',2025,12,'ZZ6000','ZZC','dim_department',['ZZEQ'],0,300,300),
('ZZSC','ZZE2',2026,1,'ZZ6000','ZZC','dim_department',['ZZER'],500,-500,0),
('ZZSC','ZZE2',2026,1,'ZZ6000','ZZC','dim_department',['ZZER'],0,500,500);
