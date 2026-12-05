-- gate: build gold_cost_allocation_frozen gold_cost_allocation gold_cost_allocation_pnl assert_cost_allocation_pnl_currency_declared
-- gate: expect gold_cost_allocation built
-- gate: expect gold_cost_allocation_pnl built
-- gate: expect assert_cost_allocation_pnl_currency_declared pass
-- konsol#754 built fixture: a slice with no trial-balance row carries the entity's declared
-- currency. Entity ZZE1 declares ZZC (silver_entity_currencies). Run ZZRF (Freeze at Approval,
-- ZZE1 ZZSC 2026 P2, Direct, IT's pool on ZZ6000 all to ZZP1) was frozen at 1,000 and its lines
-- sit in gold_cost_allocation_frozen; the scenario trial balance has since lost P2 and holds P1
-- only (IT 1,000 on ZZ6000, in ZZC). The allocated P&L therefore has two slices of ZZSC/ZZE1
-- 2026: P1 from the trial balance (a period with no run: booked 1,000, allocated 0, runs []) and
-- P2 from the frozen lines alone (booked 0, IT -1,000, ZZP1 +1,000), with no trial-balance row
-- to take a currency from. Both slices must carry ZZC. Before konsol#754 the model took the
-- currency from the slice's trial-balance rows and P2 got '': this fixture then FAILS, the test
-- naming (ZZSC, ZZE1, 2026, 2, dim_cost_center) with 2 rows. The entity row is the only place
-- ZZC can reach P2 from, so a pass shows the currency comes from the entity.
-- assert_cost_allocation_frozen_drift WARNS here, as it should: the frozen pool (1,000) no
-- longer matches the trial balance (none); the gate judges only the expectations above.
-- tables epm_gold.gold_scenario_trial_balance, epm_gold.gold_cost_allocation_frozen, epm_silver.silver_main_accounts, epm_silver.silver_entity_currencies
INSERT INTO epm_staging.cost_allocation_runs (name, rule_set, method, allocation_dimension, receiver_account_mode, allocation_account, amounts_after_approval, data_area_id, scenario_id, fiscal_year, fiscal_period) VALUES
('ZZRF','ZZRS1','Direct','dim_cost_center','Sender''s Own Accounts','','Freeze at Approval','ZZE1','ZZSC',2026,2);
INSERT INTO epm_staging.cost_allocation_run_accounts (parent, idx, main_account, declared_account) VALUES
('ZZRF',1,'ZZ6000','');
INSERT INTO epm_staging.cost_allocation_coefficients (run, origin_member, step, sender_member, receiver_member, driver, hop_kind, pool_coefficient, coefficient) VALUES
('ZZRF','ZZIT',1,'ZZIT','ZZP1','ZZHC','own',1,1);
INSERT INTO epm_silver.silver_main_accounts (main_account_id, is_pnl) VALUES
('ZZ6000',1);
INSERT INTO epm_silver.silver_entity_currencies (data_area_id, accounting_currency) VALUES
('ZZE1','ZZC');
INSERT INTO epm_gold.gold_scenario_trial_balance (scenario_id, data_area_id, fiscal_year, fiscal_period, main_account, dim_cost_center, currency, amount) VALUES
('ZZSC','ZZE1',2026,1,'ZZ6000','ZZIT','ZZC',1000);
INSERT INTO epm_gold.gold_cost_allocation_frozen (run, rule_set, method, scenario_id, data_area_id, main_account, allocation_dimension, member, line_type, hop_kind, origin_member, sender_member, receiver_member, driver, fiscal_year, fiscal_period, step, coefficient, origin_amount, amount, frozen_at) VALUES
('ZZRF','ZZRS1','Direct','ZZSC','ZZE1','ZZ6000','dim_cost_center','ZZIT','sent','own','ZZIT','ZZIT','ZZP1','ZZHC',2026,2,1,1,1000,-1000,'2026-11-01 10:00:00'),
('ZZRF','ZZRS1','Direct','ZZSC','ZZE1','ZZ6000','dim_cost_center','ZZP1','received','own','ZZIT','ZZIT','ZZP1','ZZHC',2026,2,1,1,1000,1000,'2026-11-01 10:00:00');
