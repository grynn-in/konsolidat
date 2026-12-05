-- konsol#754 clean fixture: the trial balance of every allocated P&L slice is in the entity's
-- declared currency. Entity ZZE1 declares ZZC; its ZZSC 2026 P1 trial balance (IT 1,000 and HR
-- 400 on ZZ6000, Sales -5,000 on ZZ4000) is in ZZC, and the allocated P&L slice ZZSC/ZZE1 2026
-- P1 on dim_cost_center carries ZZC. Entity ZZE2 declares ZZD and has a trial balance in ZZD,
-- but no allocated P&L row: it is outside the test's scope either way. Nothing is named.
-- tables epm_gold.gold_cost_allocation_pnl, epm_gold.gold_scenario_trial_balance, epm_silver.silver_entity_currencies
INSERT INTO epm_silver.silver_entity_currencies (data_area_id, accounting_currency) VALUES
('ZZE1','ZZC'),('ZZE2','ZZD');
INSERT INTO epm_gold.gold_scenario_trial_balance (scenario_id, data_area_id, fiscal_year, fiscal_period, main_account, dim_cost_center, currency, amount) VALUES
('ZZSC','ZZE1',2026,1,'ZZ6000','ZZIT','ZZC',1000),
('ZZSC','ZZE1',2026,1,'ZZ6000','ZZHR','ZZC',400),
('ZZSC','ZZE1',2026,1,'ZZ4000','ZZSA','ZZC',-5000),
('ZZSC','ZZE2',2026,1,'ZZ6000','ZZIT','ZZD',700);
INSERT INTO epm_gold.gold_cost_allocation_pnl (scenario_id, data_area_id, fiscal_year, fiscal_period, allocation_dimension, member, main_account, currency, booked, allocated, after, runs) VALUES
('ZZSC','ZZE1',2026,1,'dim_cost_center','ZZIT','ZZ6000','ZZC',1000,-1000,0,['ZZEP']),
('ZZSC','ZZE1',2026,1,'dim_cost_center','ZZHR','ZZ6000','ZZC',400,-400,0,['ZZEP']),
('ZZSC','ZZE1',2026,1,'dim_cost_center','ZZSA','ZZ6000','ZZC',0,1400,1400,['ZZEP']),
('ZZSC','ZZE1',2026,1,'dim_cost_center','ZZSA','ZZ4000','ZZC',-5000,0,-5000,[]);
