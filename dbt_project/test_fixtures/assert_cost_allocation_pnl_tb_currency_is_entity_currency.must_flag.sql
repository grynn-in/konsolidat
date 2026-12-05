-- gate: expect assert_cost_allocation_pnl_tb_currency_is_entity_currency flag 1
-- konsol#754 must-flag fixture: a slice whose trial balance is not in the entity's declared
-- currency is named, never picked. Entity ZZE1 declares ZZC. Its ZZSC 2026 P1 trial balance
-- (3 rows) is in ZZX, and the allocated P&L holds that slice. Its ZZSC 2025 P12 trial balance is
-- in ZZX too, but no allocated P&L row holds that slice, so it is outside the scope and not
-- named. Exactly 1 result: (ZZSC, ZZE1, 2026, 1, tb_currency ZZX) against entity currency ZZC,
-- n_rows 3. A test that read the model's stamped currency instead of the trial balance's could
-- not see the difference.
-- tables epm_gold.gold_cost_allocation_pnl, epm_gold.gold_scenario_trial_balance, epm_silver.silver_entity_currencies
INSERT INTO epm_silver.silver_entity_currencies (data_area_id, accounting_currency) VALUES
('ZZE1','ZZC');
INSERT INTO epm_gold.gold_scenario_trial_balance (scenario_id, data_area_id, fiscal_year, fiscal_period, main_account, dim_cost_center, currency, amount) VALUES
('ZZSC','ZZE1',2026,1,'ZZ6000','ZZIT','ZZX',1000),
('ZZSC','ZZE1',2026,1,'ZZ6000','ZZHR','ZZX',400),
('ZZSC','ZZE1',2026,1,'ZZ4000','ZZSA','ZZX',-5000),
('ZZSC','ZZE1',2025,12,'ZZ6000','ZZIT','ZZX',999);
INSERT INTO epm_gold.gold_cost_allocation_pnl (scenario_id, data_area_id, fiscal_year, fiscal_period, allocation_dimension, member, main_account, currency, booked, allocated, after, runs) VALUES
('ZZSC','ZZE1',2026,1,'dim_cost_center','ZZIT','ZZ6000','ZZC',1000,-1000,0,['ZZEP']),
('ZZSC','ZZE1',2026,1,'dim_cost_center','ZZHR','ZZ6000','ZZC',400,-400,0,['ZZEP']),
('ZZSC','ZZE1',2026,1,'dim_cost_center','ZZSA','ZZ6000','ZZC',0,1400,1400,['ZZEP']),
('ZZSC','ZZE1',2026,1,'dim_cost_center','ZZSA','ZZ4000','ZZC',-5000,0,-5000,[]);
