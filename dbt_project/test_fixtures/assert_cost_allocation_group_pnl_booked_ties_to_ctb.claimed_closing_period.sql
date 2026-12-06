-- gate: build gold_cost_allocation_group_pnl assert_cost_allocation_group_pnl_booked_ties_to_ctb assert_cost_allocation_group_pnl_conserved assert_cost_allocation_group_pnl_year_end_close_nets_to_zero
-- gate: expect gold_cost_allocation_group_pnl built
-- gate: expect assert_cost_allocation_group_pnl_booked_ties_to_ctb pass
-- gate: expect assert_cost_allocation_group_pnl_conserved pass
-- gate: expect assert_cost_allocation_group_pnl_year_end_close_nets_to_zero pass
-- konsol#757 review round 2, MAJOR 1: a Closing period the entity CLAIMED with its own upload. The
-- site accepts Closing-period files (tb_accepts_closing), so ZZE1 (EUR, full at 70%) uploads its P13
-- itself: silver_tb_movements synthesizes no close for a claimed Closing period, the rows carry no
-- 'Year-end close' mark (gold_trial_balance_by_partner.is_year_end_close = 0), and the CTB translates
-- them as ordinary activity: ZZ6000 -2,000 at P13's rate 1.0 is -2,000, retranslation_amount 0
-- (consolidation_core close_pnl fires only where is_year_end_close = 1). The same P1/P2 as the
-- year_end_close fixture: 1,000 at 1.1 and 1,000 at 1.3, IT's cost moved to Sales each period.
-- The view must carry -2,000 on IT/ZZ6000 in P13, as the CTB does: booked ties, and the key's
-- booked year closes at 400 in group currency, the exchange difference the consolidation itself
-- reports (it is translated as activity, so the year-end close test has no close row to judge).
-- Before the fix the view keyed the close on fiscal_periods.period_type = 'Closing' and applied
-- close_adjustment -400 to this row too (-2,400 against the CTB's -2,000): booked_ties flagged P13.
-- tables epm_staging.fiscal_periods epm_gold.gold_acquisition_adjustments epm_gold.gold_business_disposal_journal epm_gold.gold_trial_balance_by_partner
INSERT INTO epm_staging.fiscal_periods (fiscal_year, fiscal_period, period_code, period_label, period_type, start_date, end_date, quarter, status) VALUES
(2026,1,'FY2026-P01','Jan 2026','Regular','2026-01-01','2026-01-31','Q1','Open'),
(2026,2,'FY2026-P02','Feb 2026','Regular','2026-02-01','2026-02-28','Q1','Open'),
(2026,13,'FY2026-P13','Close 2026','Closing','2026-12-31','2026-12-31','Q4','Open');
INSERT INTO epm_gold.scenario_definitions (scenario_id, scenario_name, scenario_type, is_active) VALUES
('ZZSC','ZZ actual','actual',1);
INSERT INTO epm_gold.consolidation_groups (consolidation_group, data_area_id, entity_name, reporting_currency) VALUES
('ZZG','','ZZ Group','USD'),
('ZZG','ZZE1','ZZ E1','USD');
INSERT INTO epm_silver.silver_main_accounts (main_account_id, account_name, is_pnl, is_balance_sheet, fx_method) VALUES
('ZZ6000','ZZ cost',1,0,'average');
INSERT INTO epm_gold.gold_entity_ownership (consolidation_group, data_area_id, fiscal_year, fiscal_period, period_date, chain_depth, owner_group, has_complete_chain, outside_ownership_window, effective_ownership_pct, direct_ownership_pct, consolidation_method) VALUES
('ZZG','ZZE1',2026,1,'2026-01-31',1,'ZZG',1,0,0.7,0.7,'full'),
('ZZG','ZZE1',2026,2,'2026-02-28',1,'ZZG',1,0,0.7,0.7,'full'),
('ZZG','ZZE1',2026,13,'2026-12-31',1,'ZZG',1,0,0.7,0.7,'full');
-- the entity's own trial balance rows, every one activity: no 'Year-end close' mark anywhere
INSERT INTO epm_gold.gold_trial_balance_by_partner (data_area_id, fiscal_year, fiscal_period, main_account, account_name, account_type_name, is_balance_sheet, is_pnl, partner_data_area_id, period_debit, period_credit, period_net_amount, is_year_end_close) VALUES
('ZZE1',2026,1,'ZZ6000','ZZ cost','Expense',0,1,'',1000,0,1000,0),
('ZZE1',2026,2,'ZZ6000','ZZ cost','Expense',0,1,'',1000,0,1000,0),
('ZZE1',2026,13,'ZZ6000','ZZ cost','Expense',0,1,'',0,2000,-2000,0);
INSERT INTO epm_gold.gold_consolidated_trial_balance (consolidation_group, data_area_id, fiscal_year, fiscal_period, main_account, account_name, account_type_name, is_balance_sheet, is_pnl, is_equity, local_amount, accounting_currency, reporting_currency, ownership_pct, consolidation_method, closing_rate, average_rate, historical_equity_rate, translation_rate, translated_amount, group_amount, nci_amount, partner_data_area_id, retranslation_amount) VALUES
('ZZG','ZZE1',2026,1,'ZZ6000','ZZ cost','Expense',0,1,0,1000,'EUR','USD',0.7,'full',1.2,1.1,NULL,1.1,1100,1100,330,'',0),
('ZZG','ZZE1',2026,2,'ZZ6000','ZZ cost','Expense',0,1,0,1000,'EUR','USD',0.7,'full',1.25,1.3,NULL,1.3,1300,1300,390,'',0),
('ZZG','ZZE1',2026,13,'ZZ6000','ZZ cost','Expense',0,1,0,-2000,'EUR','USD',0.7,'full',1.0,1.0,NULL,1.0,-2000,-2000,-600,'',0);
INSERT INTO epm_gold.gold_cost_allocation_pnl (scenario_id, data_area_id, fiscal_year, fiscal_period, allocation_dimension, member, main_account, currency, booked, allocated, after, runs) VALUES
('ZZSC','ZZE1',2026,1,'dim_cost_center','ZZIT','ZZ6000','EUR',1000,-1000,0,['ZZR1']),
('ZZSC','ZZE1',2026,1,'dim_cost_center','ZZSA','ZZ6000','EUR',0,1000,1000,['ZZR1']),
('ZZSC','ZZE1',2026,2,'dim_cost_center','ZZIT','ZZ6000','EUR',1000,-1000,0,['ZZR2']),
('ZZSC','ZZE1',2026,2,'dim_cost_center','ZZSA','ZZ6000','EUR',0,1000,1000,['ZZR2']),
('ZZSC','ZZE1',2026,13,'dim_cost_center','ZZIT','ZZ6000','EUR',-2000,0,-2000,[]);
