-- gate: expect assert_cost_allocation_pnl_conserved flag 3
-- konsol#269 option E stage B must-flag fixture, two broken slices.
-- P1: Sales on ZZ6000 shows after 876 for booked 0 + allocated 875, so the row
--     identity fails (1 row) and the slice's Σ after (-3,599) is not Σ booked
--     (-3,600) (1 row).
-- P2: every row is consistent, but the lines do not net to zero: IT is relieved
--     by 1,000 and Sales receives 1,005, so Σ after (1,005) is not Σ booked
--     (1,000) (1 row).
-- tables epm_gold.gold_cost_allocation_pnl
INSERT INTO epm_gold.gold_cost_allocation_pnl (scenario_id, data_area_id, fiscal_year, fiscal_period, allocation_dimension, member, main_account, currency, booked, allocated, after, runs) VALUES
('ZZSC','ZZE1',2026,1,'dim_cost_center','ZZIT','ZZ6000','ZZC',1000,-1000,0,['ZZEP']),
('ZZSC','ZZE1',2026,1,'dim_cost_center','ZZHR','ZZ6000','ZZC',400,-400,0,['ZZEP']),
('ZZSC','ZZE1',2026,1,'dim_cost_center','ZZSA','ZZ6000','ZZC',0,875,876,['ZZEP']),
('ZZSC','ZZE1',2026,1,'dim_cost_center','ZZOP','ZZ6000','ZZC',0,525,525,['ZZEP']),
('ZZSC','ZZE1',2026,1,'dim_cost_center','ZZSA','ZZ4000','ZZC',-5000,0,-5000,[]),
('ZZSC','ZZE1',2026,2,'dim_cost_center','ZZIT','ZZ6000','ZZC',1000,-1000,0,['ZZEQ']),
('ZZSC','ZZE1',2026,2,'dim_cost_center','ZZSA','ZZ6000','ZZC',0,1005,1005,['ZZEQ']);
