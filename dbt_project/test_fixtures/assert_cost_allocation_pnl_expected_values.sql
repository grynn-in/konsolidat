-- gate: build gold_cost_allocation_frozen gold_cost_allocation gold_cost_allocation_pnl assert_cost_allocation_pnl_expected_values
-- gate: expect gold_cost_allocation built
-- gate: expect gold_cost_allocation_pnl built
-- gate: expect assert_cost_allocation_pnl_expected_values pass
-- konsol#269 option E stage B built fixture: the worked example's allocated P&L, value by
-- value. Run ZZEP (Step-Down, Sender's Own Accounts, Follow Latest Data, ZZE1 ZZSC 2026 P1,
-- dim_cost_center) carries the coefficients of the worked example in macros/cost_allocation.sql:
-- IT -> HR .2, Sales .5, Ops .3; HR passes IT's 200 on as Sales .125 / Ops .075 of IT's pool and
-- its own 400 as Sales .625 / Ops .375. Entity ZZE1 declares ZZC (silver_entity_currencies),
-- the currency every row carries (konsol#754). The trial balance (in ZZC) holds the pools on
-- ZZ6000 (IT 1,000, HR 400, and 10 on no member), revenue ZZ4000 at Sales -5,000 that no run
-- touches, and a balance-sheet account ZZ1000 at Sales 250 that must not appear. The chart
-- (silver_main_accounts) says which accounts are P&L.
-- Expected rows: IT/ZZ6000 1,000 -1,000 0; HR/ZZ6000 400 -400 0; Sales/ZZ6000 0 875 875;
-- Ops/ZZ6000 0 525 525; Sales/ZZ4000 -5,000 0 -5,000, runs []; ''/ZZ6000 10 0 10, runs [];
-- every row in ZZC, the entity's currency; no ZZ1000 row.
-- tables epm_gold.gold_scenario_trial_balance, epm_gold.gold_cost_allocation_frozen, epm_silver.silver_main_accounts, epm_silver.silver_entity_currencies
INSERT INTO epm_staging.cost_allocation_runs (name, rule_set, method, allocation_dimension, receiver_account_mode, allocation_account, amounts_after_approval, data_area_id, scenario_id, fiscal_year, fiscal_period) VALUES
('ZZEP','ZZRS1','Step-Down','dim_cost_center','Sender''s Own Accounts','','Follow Latest Data','ZZE1','ZZSC',2026,1);
INSERT INTO epm_staging.cost_allocation_run_accounts (parent, idx, main_account, declared_account) VALUES
('ZZEP',1,'ZZ6000','');
INSERT INTO epm_staging.cost_allocation_coefficients (run, origin_member, step, sender_member, receiver_member, driver, hop_kind, pool_coefficient, coefficient) VALUES
('ZZEP','ZZIT',1,'ZZIT','ZZHR','ZZ Headcount','own',1,0.2),
('ZZEP','ZZIT',1,'ZZIT','ZZSA','ZZ Headcount','own',1,0.5),
('ZZEP','ZZIT',1,'ZZIT','ZZOP','ZZ Headcount','own',1,0.3),
('ZZEP','ZZIT',2,'ZZHR','ZZSA','ZZ Headcount','pass',0.2,0.125),
('ZZEP','ZZIT',2,'ZZHR','ZZOP','ZZ Headcount','pass',0.2,0.075),
('ZZEP','ZZHR',2,'ZZHR','ZZSA','ZZ Headcount','own',1,0.625),
('ZZEP','ZZHR',2,'ZZHR','ZZOP','ZZ Headcount','own',1,0.375);
INSERT INTO epm_silver.silver_main_accounts (main_account_id, is_pnl) VALUES
('ZZ6000',1),('ZZ4000',1),('ZZ1000',0);
INSERT INTO epm_silver.silver_entity_currencies (data_area_id, accounting_currency) VALUES
('ZZE1','ZZC');
INSERT INTO epm_gold.gold_scenario_trial_balance (scenario_id, data_area_id, fiscal_year, fiscal_period, main_account, dim_cost_center, currency, amount) VALUES
('ZZSC','ZZE1',2026,1,'ZZ6000','ZZIT','ZZC',1000),
('ZZSC','ZZE1',2026,1,'ZZ6000','ZZHR','ZZC',400),
('ZZSC','ZZE1',2026,1,'ZZ6000','','ZZC',10),
('ZZSC','ZZE1',2026,1,'ZZ4000','ZZSA','ZZC',-5000),
('ZZSC','ZZE1',2026,1,'ZZ1000','ZZSA','ZZC',250);
