-- gate: expect assert_cost_allocation_group_pnl_conserved flag 1
-- konsol#269 option E final stage must-flag: a group view slice whose allocation account
-- translates at another rate than the pool. ZZE1 2026 P1 (ZZG, ZZSC): IT relieved of 1,000 on
-- ZZ6000 at 1.1 (-1,100), Sales receives 600 on ZZ6000 at 1.1 (660), Ops receives 400 on ZZ6999 at
-- 1.2 (480): the translated allocated amounts sum to 40, not 0, and the row names both rates.
-- P2 of the same entity conserves (-1,100 + 1,100) and must not flag. Seeded into the view's
-- table directly, so the test judges the shape it reads, not the model that fills it.
INSERT INTO epm_gold.gold_cost_allocation_group_pnl (consolidation_group, scenario_id, data_area_id, fiscal_year, fiscal_period, allocation_dimension, member, main_account, currency, group_currency, consolidation_method, ownership_pct, group_share, translation_rate, rate_source, booked_local, allocated_local, after_local, booked_amount, allocated_amount, after_amount, runs) VALUES
('ZZG','ZZSC','ZZE1',2026,1,'dim_cost_center','ZZIT','ZZ6000','EUR','USD','full',0.7,1,1.1,'account',1000,-1000,0,1100,-1100,0,['ZZR1']),
('ZZG','ZZSC','ZZE1',2026,1,'dim_cost_center','ZZSA','ZZ6000','EUR','USD','full',0.7,1,1.1,'account',0,600,600,0,660,660,['ZZR1']),
('ZZG','ZZSC','ZZE1',2026,1,'dim_cost_center','ZZOP','ZZ6999','EUR','USD','full',0.7,1,1.2,'entity_period',0,400,400,0,480,480,['ZZR1']),
('ZZG','ZZSC','ZZE1',2026,2,'dim_cost_center','ZZIT','ZZ6000','EUR','USD','full',0.7,1,1.1,'account',1000,-1000,0,1100,-1100,0,['ZZR3']),
('ZZG','ZZSC','ZZE1',2026,2,'dim_cost_center','ZZSA','ZZ6000','EUR','USD','full',0.7,1,1.1,'account',0,1000,1000,0,1100,1100,['ZZR3']);
