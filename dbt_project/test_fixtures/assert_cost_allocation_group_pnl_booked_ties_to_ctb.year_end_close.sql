-- gate: build gold_cost_allocation_group_pnl assert_cost_allocation_group_pnl_booked_ties_to_ctb assert_cost_allocation_group_pnl_conserved assert_cost_allocation_group_pnl_year_end_close_nets_to_zero assert_cost_allocation_group_pnl_expected_values
-- gate: expect gold_cost_allocation_group_pnl built
-- gate: expect assert_cost_allocation_group_pnl_booked_ties_to_ctb pass
-- gate: expect assert_cost_allocation_group_pnl_conserved pass
-- gate: expect assert_cost_allocation_group_pnl_year_end_close_nets_to_zero pass
-- gate: expect assert_cost_allocation_group_pnl_expected_values pass
-- konsol#757 review M2: a year of moving average rates closed in P13; the group view's booked P&L
-- through the Closing period is 0, as the CTB's is (konsolidat#259-1). Group ZZG (USD); ZZE3 (EUR,
-- full at 70%) books 1,000 on ZZ6000 in P1 at Average 1.1 (1,100) and 1,000 in P2 at 1.3 (1,300);
-- run ZZR1/ZZR2 move IT's 1,000 to Sales each period. P13 (Closing) holds the year-end close that
-- silver_tb_movements synthesized (the entity did not claim P13): IT's ZZ6000 is reversed, -2,000,
-- at the period's rate 1.0 (P12's average), and the row carries the core's close mark,
-- gold_trial_balance_by_partner.is_year_end_close = 1 (review round 2, MAJOR 1: the mark, not the
-- period type, is what the core's close_pnl fires on; the claimed_closing_period fixture holds the
-- other case). The CTB's close row is (-2,000 + 2,000) x 1.0 - 2,400 = -2,400 (retranslation_amount
-- -400, the core's pnl_close_adjustment), seeded as the core writes it. The view must carry -2,400 on
-- IT/ZZ6000 in P13 too, so booked ties there and IT's booked amount 1,100 + 1,300 - 2,400 nets to 0.
-- Before the fix the view translated the close as activity (-2,000): booked_ties flagged P13 and the
-- year closed 400 short. No run posts in P13: allocated is 0 there and conserved holds in every period.
-- The hand table (review round 2, m-b) pins every row, P13's included, so a view that dropped the
-- close row would fail here instead of passing on fewer rows: see the .must_flag twin.
-- tables epm_staging.fiscal_periods epm_gold.gold_acquisition_adjustments epm_gold.gold_business_disposal_journal epm_gold.gold_trial_balance_by_partner
INSERT INTO epm_staging.fiscal_periods (fiscal_year, fiscal_period, period_code, period_label, period_type, start_date, end_date, quarter, status) VALUES
(2026,1,'FY2026-P01','Jan 2026','Regular','2026-01-01','2026-01-31','Q1','Open'),
(2026,2,'FY2026-P02','Feb 2026','Regular','2026-02-01','2026-02-28','Q1','Open'),
(2026,13,'FY2026-P13','Close 2026','Closing','2026-12-31','2026-12-31','Q4','Open');
INSERT INTO epm_gold.scenario_definitions (scenario_id, scenario_name, scenario_type, is_active) VALUES
('ZZSC','ZZ actual','actual',1);
INSERT INTO epm_gold.consolidation_groups (consolidation_group, data_area_id, entity_name, reporting_currency) VALUES
('ZZG','','ZZ Group','USD'),
('ZZG','ZZE3','ZZ E3','USD');
INSERT INTO epm_silver.silver_main_accounts (main_account_id, account_name, is_pnl, is_balance_sheet, fx_method) VALUES
('ZZ6000','ZZ cost',1,0,'average');
INSERT INTO epm_gold.gold_entity_ownership (consolidation_group, data_area_id, fiscal_year, fiscal_period, period_date, chain_depth, owner_group, has_complete_chain, outside_ownership_window, effective_ownership_pct, direct_ownership_pct, consolidation_method) VALUES
('ZZG','ZZE3',2026,1,'2026-01-31',1,'ZZG',1,0,0.7,0.7,'full'),
('ZZG','ZZE3',2026,2,'2026-02-28',1,'ZZG',1,0,0.7,0.7,'full'),
('ZZG','ZZE3',2026,13,'2026-12-31',1,'ZZG',1,0,0.7,0.7,'full');
-- the entity's trial balance rows as silver marks them: activity in P1 and P2, the synthesized close in P13
INSERT INTO epm_gold.gold_trial_balance_by_partner (data_area_id, fiscal_year, fiscal_period, main_account, account_name, account_type_name, is_balance_sheet, is_pnl, partner_data_area_id, period_debit, period_credit, period_net_amount, is_year_end_close) VALUES
('ZZE3',2026,1,'ZZ6000','ZZ cost','Expense',0,1,'',1000,0,1000,0),
('ZZE3',2026,2,'ZZ6000','ZZ cost','Expense',0,1,'',1000,0,1000,0),
('ZZE3',2026,13,'ZZ6000','ZZ cost','Expense',0,1,'',0,2000,-2000,1);
INSERT INTO epm_gold.gold_consolidated_trial_balance (consolidation_group, data_area_id, fiscal_year, fiscal_period, main_account, account_name, account_type_name, is_balance_sheet, is_pnl, is_equity, local_amount, accounting_currency, reporting_currency, ownership_pct, consolidation_method, closing_rate, average_rate, historical_equity_rate, translation_rate, translated_amount, group_amount, nci_amount, partner_data_area_id, retranslation_amount) VALUES
('ZZG','ZZE3',2026,1,'ZZ6000','ZZ cost','Expense',0,1,0,1000,'EUR','USD',0.7,'full',1.2,1.1,NULL,1.1,1100,1100,330,'',0),
('ZZG','ZZE3',2026,2,'ZZ6000','ZZ cost','Expense',0,1,0,1000,'EUR','USD',0.7,'full',1.25,1.3,NULL,1.3,1300,1300,390,'',0),
('ZZG','ZZE3',2026,13,'ZZ6000','ZZ cost','Expense',0,1,0,-2000,'EUR','USD',0.7,'full',1.0,1.0,NULL,1.0,-2400,-2400,-720,'',-400);
INSERT INTO epm_gold.gold_cost_allocation_pnl (scenario_id, data_area_id, fiscal_year, fiscal_period, allocation_dimension, member, main_account, currency, booked, allocated, after, runs) VALUES
('ZZSC','ZZE3',2026,1,'dim_cost_center','ZZIT','ZZ6000','EUR',1000,-1000,0,['ZZR1']),
('ZZSC','ZZE3',2026,1,'dim_cost_center','ZZSA','ZZ6000','EUR',0,1000,1000,['ZZR1']),
('ZZSC','ZZE3',2026,2,'dim_cost_center','ZZIT','ZZ6000','EUR',1000,-1000,0,['ZZR2']),
('ZZSC','ZZE3',2026,2,'dim_cost_center','ZZSA','ZZ6000','EUR',0,1000,1000,['ZZR2']),
('ZZSC','ZZE3',2026,13,'dim_cost_center','ZZIT','ZZ6000','EUR',-2000,0,-2000,[]);
