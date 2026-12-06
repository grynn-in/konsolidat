-- gate: expect assert_cost_allocation_group_pnl_entity_resolved flag 2
-- konsol#269 option E final stage must-flag, both cases of an allocated entity the view cannot
-- translate. Actual scenario ZZSC, group ZZG, 2026 P1:
--   1. ZZE3 has allocated P&L rows and gold_entity_ownership consolidates it into ZZG (full,
--      complete chain), but the CTB holds no ZZE3 row for the period: 1 row, no account.
--   2. ZZE1 is in the CTB (ZZ6000) and allocates on ZZ3100, which the chart declares at the
--      historical rate; the CTB holds no ZZE1 row for ZZ3100: 1 row, naming the account.
-- ZZE1's ZZ6000 rows resolve and must not flag. Seeded as the chain and the allocation write them.
INSERT INTO epm_gold.scenario_definitions (scenario_id, scenario_name, scenario_type, is_active) VALUES
('ZZSC','ZZ actual','actual',1);
INSERT INTO epm_silver.silver_main_accounts (main_account_id, account_name, is_pnl, is_balance_sheet, fx_method) VALUES
('ZZ6000','ZZ cost',1,0,'average'),
('ZZ3100','ZZ equity',0,1,'historical');
INSERT INTO epm_gold.gold_entity_ownership (consolidation_group, data_area_id, fiscal_year, fiscal_period, period_date, chain_depth, owner_group, has_complete_chain, outside_ownership_window, effective_ownership_pct, direct_ownership_pct, consolidation_method) VALUES
('ZZG','ZZE1',2026,1,'2026-01-31',1,'ZZG',1,0,0.7,0.7,'full'),
('ZZG','ZZE3',2026,1,'2026-01-31',1,'ZZG',1,0,1.0,1.0,'full');
INSERT INTO epm_gold.gold_consolidated_trial_balance (consolidation_group, data_area_id, fiscal_year, fiscal_period, main_account, account_name, account_type_name, is_balance_sheet, is_pnl, is_equity, local_amount, accounting_currency, reporting_currency, ownership_pct, consolidation_method, closing_rate, average_rate, historical_equity_rate, translation_rate, translated_amount, group_amount, nci_amount, partner_data_area_id) VALUES
('ZZG','ZZE1',2026,1,'ZZ6000','ZZ cost','Expense',0,1,0,1000,'EUR','USD',0.7,'full',1.2,1.1,NULL,1.1,1100,1100,330,'');
INSERT INTO epm_gold.gold_cost_allocation_pnl (scenario_id, data_area_id, fiscal_year, fiscal_period, allocation_dimension, member, main_account, currency, booked, allocated, after, runs) VALUES
('ZZSC','ZZE1',2026,1,'dim_cost_center','ZZIT','ZZ6000','EUR',1000,-1000,0,['ZZR1']),
('ZZSC','ZZE1',2026,1,'dim_cost_center','ZZSA','ZZ6000','EUR',0,700,700,['ZZR1']),
('ZZSC','ZZE1',2026,1,'dim_cost_center','ZZOP','ZZ3100','EUR',0,300,300,['ZZR1']),
('ZZSC','ZZE3',2026,1,'dim_cost_center','ZZIT','ZZ6000','GBP',500,-500,0,['ZZR4']),
('ZZSC','ZZE3',2026,1,'dim_cost_center','ZZSA','ZZ6000','GBP',0,500,500,['ZZR4']);
