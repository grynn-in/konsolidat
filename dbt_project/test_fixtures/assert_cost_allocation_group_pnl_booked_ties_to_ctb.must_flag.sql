-- gate: expect assert_cost_allocation_group_pnl_booked_ties_to_ctb flag 1
-- konsol#269 option E final stage must-flag: the view's booked amount disagrees with the CTB.
-- ZZE1 2026 P1 ZZ6000: the view says 1,100 (IT 1,100 + Sales 0), the CTB's group_amount says
-- 1,000: 1 row. Two cases that must NOT flag prove the test's edges: P2 agrees on ZZ6000
-- (1,100 both sides); and 2026 P13, declared a Closing period, agrees once the view carries the
-- CTB's close adjustment (local 500 x 1.0 - 50 = 450 on both sides; konsol#757 review M2: the
-- Closing period is compared like any other period, nothing is excluded by period type).
-- Seeded into the view's table and the CTB directly.
INSERT INTO epm_staging.fiscal_periods (fiscal_year, fiscal_period, period_code, period_label, period_type, start_date, end_date, quarter, status) VALUES
(2026,1,'FY2026-P01','Jan 2026','Regular','2026-01-01','2026-01-31','Q1','Open'),
(2026,2,'FY2026-P02','Feb 2026','Regular','2026-02-01','2026-02-28','Q1','Open'),
(2026,13,'FY2026-P13','Close 2026','Closing','2026-12-31','2026-12-31','Q4','Open');
INSERT INTO epm_gold.gold_cost_allocation_group_pnl (consolidation_group, scenario_id, data_area_id, fiscal_year, fiscal_period, allocation_dimension, member, main_account, currency, group_currency, consolidation_method, ownership_pct, group_share, translation_rate, rate_source, booked_local, allocated_local, after_local, booked_amount, allocated_amount, after_amount, runs) VALUES
('ZZG','ZZSC','ZZE1',2026,1,'dim_cost_center','ZZIT','ZZ6000','EUR','USD','full',0.7,1,1.1,'account',1000,-1000,0,1100,-1100,0,['ZZR1']),
('ZZG','ZZSC','ZZE1',2026,1,'dim_cost_center','ZZSA','ZZ6000','EUR','USD','full',0.7,1,1.1,'account',0,1000,1000,0,1100,1100,['ZZR1']),
('ZZG','ZZSC','ZZE1',2026,2,'dim_cost_center','ZZIT','ZZ6000','EUR','USD','full',0.7,1,1.1,'account',1000,-1000,0,1100,-1100,0,['ZZR3']),
('ZZG','ZZSC','ZZE1',2026,2,'dim_cost_center','ZZSA','ZZ6000','EUR','USD','full',0.7,1,1.1,'account',0,1000,1000,0,1100,1100,['ZZR3']),
('ZZG','ZZSC','ZZE1',2026,13,'dim_cost_center','ZZIT','ZZ6000','EUR','USD','full',0.7,1,1.0,'account',500,0,500,450,0,450,[]);
INSERT INTO epm_gold.gold_consolidated_trial_balance (consolidation_group, data_area_id, fiscal_year, fiscal_period, main_account, account_name, account_type_name, is_balance_sheet, is_pnl, is_equity, local_amount, accounting_currency, reporting_currency, ownership_pct, consolidation_method, closing_rate, average_rate, historical_equity_rate, translation_rate, translated_amount, group_amount, nci_amount, partner_data_area_id) VALUES
('ZZG','ZZE1',2026,1,'ZZ6000','ZZ cost','Expense',0,1,0,1000,'EUR','USD',0.7,'full',1.2,1.1,NULL,1.1,1100,1000,330,''),
('ZZG','ZZE1',2026,2,'ZZ6000','ZZ cost','Expense',0,1,0,1000,'EUR','USD',0.7,'full',1.2,1.1,NULL,1.1,1100,1100,330,''),
('ZZG','ZZE1',2026,13,'ZZ6000','ZZ cost','Expense',0,1,0,500,'EUR','USD',0.7,'full',1.0,1.0,NULL,1.0,450,450,135,'');
