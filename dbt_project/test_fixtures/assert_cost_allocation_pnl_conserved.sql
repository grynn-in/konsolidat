-- konsol#269 option E stage B clean fixture: an allocated P&L that conserves.
-- Slice ZZSC/ZZE1 2026 P1 on dim_cost_center, the worked example (Step-Down, Sender's
-- Own Accounts): on ZZ6000 IT 1,000 - 1,000, HR 400 - 400, Sales 0 + 875, Ops 0 + 525;
-- revenue ZZ4000 at Sales -5,000, untouched. Σ booked = Σ after = -3,600, and every
-- row's after is booked + allocated.
-- tables epm_gold.gold_cost_allocation_pnl
INSERT INTO epm_gold.gold_cost_allocation_pnl (scenario_id, data_area_id, fiscal_year, fiscal_period, allocation_dimension, member, main_account, currency, booked, allocated, after, runs) VALUES
('ZZSC','ZZE1',2026,1,'dim_cost_center','ZZIT','ZZ6000','ZZC',1000,-1000,0,['ZZEP']),
('ZZSC','ZZE1',2026,1,'dim_cost_center','ZZHR','ZZ6000','ZZC',400,-400,0,['ZZEP']),
('ZZSC','ZZE1',2026,1,'dim_cost_center','ZZSA','ZZ6000','ZZC',0,875,875,['ZZEP']),
('ZZSC','ZZE1',2026,1,'dim_cost_center','ZZOP','ZZ6000','ZZC',0,525,525,['ZZEP']),
('ZZSC','ZZE1',2026,1,'dim_cost_center','ZZSA','ZZ4000','ZZC',-5000,0,-5000,[]);
