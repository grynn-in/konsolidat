-- gate: build gold_cost_allocation_frozen gold_cost_allocation gold_cost_allocation_pnl assert_cost_allocation_pnl_year_to_date
-- gate: expect gold_cost_allocation built
-- gate: expect gold_cost_allocation_pnl built
-- gate: expect assert_cost_allocation_pnl_year_to_date flag 2
-- konsol#269 option E stage B must-flag (scope amended 5 Dec 2026): the same two runs and trial balance,
-- but P2 books IT 1,100 on ZZ6000 where the test expects 1,000. Every other allocation test passes;
-- the P2 IT row flags as one expected row the model lacks and one model row not expected: 2 rows.
-- tables epm_gold.gold_scenario_trial_balance, epm_gold.gold_cost_allocation_frozen, epm_silver.silver_main_accounts, epm_silver.silver_entity_currencies
INSERT INTO epm_staging.cost_allocation_runs (name, rule_set, method, allocation_dimension, receiver_account_mode, allocation_account, amounts_after_approval, data_area_id, scenario_id, fiscal_year, fiscal_period) VALUES
('ZZEP','ZZRS1','Step-Down','dim_cost_center','Sender''s Own Accounts','','Follow Latest Data','ZZE1','ZZSC',2026,1),
('ZZEY','ZZRS2','Direct','dim_cost_center','Sender''s Own Accounts','','Follow Latest Data','ZZE1','ZZSC',2026,3);
INSERT INTO epm_staging.cost_allocation_run_accounts (parent, idx, main_account, declared_account) VALUES
('ZZEP',1,'ZZ6000',''),('ZZEY',1,'ZZ6000','');
INSERT INTO epm_staging.cost_allocation_coefficients (run, origin_member, step, sender_member, receiver_member, driver, hop_kind, pool_coefficient, coefficient) VALUES
('ZZEP','ZZIT',1,'ZZIT','ZZHR','ZZ Headcount','own',1,0.2),
('ZZEP','ZZIT',1,'ZZIT','ZZSA','ZZ Headcount','own',1,0.5),
('ZZEP','ZZIT',1,'ZZIT','ZZOP','ZZ Headcount','own',1,0.3),
('ZZEP','ZZIT',2,'ZZHR','ZZSA','ZZ Headcount','pass',0.2,0.125),
('ZZEP','ZZIT',2,'ZZHR','ZZOP','ZZ Headcount','pass',0.2,0.075),
('ZZEP','ZZHR',2,'ZZHR','ZZSA','ZZ Headcount','own',1,0.625),
('ZZEP','ZZHR',2,'ZZHR','ZZOP','ZZ Headcount','own',1,0.375),
('ZZEY','ZZIT',1,'ZZIT','ZZSA','ZZ Headcount','own',1,1);
INSERT INTO epm_silver.silver_main_accounts (main_account_id, is_pnl) VALUES
('ZZ6000',1),('ZZ4000',1),('ZZ1000',0);
INSERT INTO epm_silver.silver_entity_currencies (data_area_id, accounting_currency) VALUES
('ZZE1','ZZC');
INSERT INTO epm_gold.gold_scenario_trial_balance (scenario_id, data_area_id, fiscal_year, fiscal_period, main_account, dim_cost_center, currency, amount) VALUES
('ZZSC','ZZE1',2026,1,'ZZ6000','ZZIT','ZZC',1000),
('ZZSC','ZZE1',2026,1,'ZZ6000','ZZHR','ZZC',400),
('ZZSC','ZZE1',2026,1,'ZZ6000','','ZZC',10),
('ZZSC','ZZE1',2026,1,'ZZ4000','ZZSA','ZZC',-5000),
('ZZSC','ZZE1',2026,2,'ZZ6000','ZZIT','ZZC',1100),
('ZZSC','ZZE1',2026,2,'ZZ6000','ZZHR','ZZC',400),
('ZZSC','ZZE1',2026,2,'ZZ4000','ZZSA','ZZC',-5500),
('ZZSC','ZZE1',2026,2,'ZZ1000','ZZSA','ZZC',250),
('ZZSC','ZZE1',2026,3,'ZZ6000','ZZIT','ZZC',1000),
('ZZSC','ZZE1',2026,3,'ZZ4000','ZZSA','ZZC',-6000),
('ZZSC','ZZE1',2025,12,'ZZ6000','ZZIT','ZZC',999);
