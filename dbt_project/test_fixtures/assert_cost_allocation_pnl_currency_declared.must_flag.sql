-- gate: expect assert_cost_allocation_pnl_currency_declared flag 1
-- konsol#754 must-flag fixture: an allocated P&L slice with a blank currency is named. Slice
-- ZZSC/ZZE1 2026 P1 on dim_cost_center carries ZZC on every row; slice ZZSC/ZZE1 2026 P2 (a
-- period with frozen lines and no trial-balance row, the shape that produced the blank) has ''
-- on both its rows. Exactly 1 result: (ZZSC, ZZE1, 2026, 2, dim_cost_center) with n_rows 2.
-- A test that cannot see the blank cannot name it.
-- tables epm_gold.gold_cost_allocation_pnl
INSERT INTO epm_gold.gold_cost_allocation_pnl (scenario_id, data_area_id, fiscal_year, fiscal_period, allocation_dimension, member, main_account, currency, booked, allocated, after, runs) VALUES
('ZZSC','ZZE1',2026,1,'dim_cost_center','ZZIT','ZZ6000','ZZC',1000,0,1000,[]),
('ZZSC','ZZE1',2026,1,'dim_cost_center','ZZSA','ZZ4000','ZZC',-5000,0,-5000,[]),
('ZZSC','ZZE1',2026,2,'dim_cost_center','ZZIT','ZZ6000','',0,-1000,-1000,['ZZRF']),
('ZZSC','ZZE1',2026,2,'dim_cost_center','ZZP1','ZZ6000','',0,1000,1000,['ZZRF']);
