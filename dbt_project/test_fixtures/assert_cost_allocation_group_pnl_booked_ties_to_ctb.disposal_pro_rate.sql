-- gate: build gold_cost_allocation_group_pnl assert_cost_allocation_group_pnl_booked_ties_to_ctb assert_cost_allocation_group_pnl_conserved assert_cost_allocation_group_pnl_entity_resolved assert_cost_allocation_group_pnl_expected_values
-- gate: expect gold_cost_allocation_group_pnl built
-- gate: expect assert_cost_allocation_group_pnl_booked_ties_to_ctb pass
-- gate: expect assert_cost_allocation_group_pnl_conserved pass
-- gate: expect assert_cost_allocation_group_pnl_entity_resolved pass
-- gate: expect assert_cost_allocation_group_pnl_expected_values pass
-- konsol#757 review M1: an entity sold mid-period under 'Pro-rate by days'; the view's share follows the
-- fraction the consolidation applies downstream of the CTB. Group ZZG (USD, root treatment Pro-rate by
-- days) sells all of ZZE1 (EUR, full at 70%) on 2026-06-20; P6 is 30 days, so the group did not hold 10
-- of them and the disposal journal's line 105 removes 10/30 of each P&L account's group_amount:
-- ZZ6000 1,100 x 1/3 = -366.67, ZZ4000 -5,500 x 1/3 = +1,833.33 (the lines are seeded as the journal
-- writes them, the journal itself being pinned by its own fixtures). The CTB still carries the whole
-- period (1,100 and -5,500), as it does live: pro-rating sits in the journals.
-- Run ZZR1 moves IT's 1,000 on ZZ6000 to Sales 600 (on ZZ6000) and Ops 400 on ZZ6999, a declared
-- allocation account with no trial balance row; revenue ZZ4000 at Sales -5,000 is untouched.
-- Expected (USD, period_fraction 2/3): IT/ZZ6000 733.33 -733.33 0; Sales/ZZ6000 0 440 440; Ops/ZZ6999
-- 0 293.33 293.33; Sales/ZZ4000 -3,666.67. Booked ties to CTB + line 105 on both accounts the CTB holds
-- (733.33 and -3,666.67); the slice conserves; nothing is unresolved. Before the fix the view carried
-- the whole period (1,100 and -5,500) and booked_ties flagged both accounts.
-- The hand table (review round 2, m-a) pins allocated_amount at the fraction too: booked_ties cannot
-- see allocated, so without it a view that cut booked and left allocated whole would pass; the
-- .must_flag twin drops the journal lines and shows the hand table catch the whole-period amounts.
-- tables epm_staging.fiscal_periods epm_gold.gold_acquisition_adjustments epm_gold.gold_business_disposal_journal epm_gold.gold_trial_balance_by_partner (no row: nothing closes in P6)
ALTER TABLE epm_gold.consolidation_groups ADD COLUMN IF NOT EXISTS partial_period_treatment String DEFAULT '';
INSERT INTO epm_staging.fiscal_periods (fiscal_year, fiscal_period, period_code, period_label, period_type, start_date, end_date, quarter, status) VALUES
(2026,6,'FY2026-P06','Jun 2026','Regular','2026-06-01','2026-06-30','Q2','Open');
INSERT INTO epm_gold.scenario_definitions (scenario_id, scenario_name, scenario_type, is_active) VALUES
('ZZSC','ZZ actual','actual',1);
INSERT INTO epm_gold.consolidation_groups (consolidation_group, data_area_id, entity_name, reporting_currency, partial_period_treatment) VALUES
('ZZG','','ZZ Group','USD','Pro-rate by days'),
('ZZG','ZZE1','ZZ E1','USD','');
INSERT INTO epm_silver.silver_main_accounts (main_account_id, account_name, is_pnl, is_balance_sheet, fx_method) VALUES
('ZZ6000','ZZ cost',1,0,'average'),
('ZZ6999','ZZ allocated cost',1,0,'average'),
('ZZ4000','ZZ revenue',1,0,'average');
INSERT INTO epm_gold.gold_entity_ownership (consolidation_group, data_area_id, fiscal_year, fiscal_period, period_date, chain_depth, owner_group, has_complete_chain, outside_ownership_window, effective_ownership_pct, direct_ownership_pct, consolidation_method) VALUES
('ZZG','ZZE1',2026,6,'2026-06-30',1,'ZZG',1,0,0.7,0.7,'full');
INSERT INTO epm_gold.gold_consolidated_trial_balance (consolidation_group, data_area_id, fiscal_year, fiscal_period, main_account, account_name, account_type_name, is_balance_sheet, is_pnl, is_equity, local_amount, accounting_currency, reporting_currency, ownership_pct, consolidation_method, closing_rate, average_rate, historical_equity_rate, translation_rate, translated_amount, group_amount, nci_amount, partner_data_area_id) VALUES
('ZZG','ZZE1',2026,6,'ZZ6000','ZZ cost','Expense',0,1,0,1000,'EUR','USD',0.7,'full',1.2,1.1,NULL,1.1,1100,1100,330,''),
('ZZG','ZZE1',2026,6,'ZZ4000','ZZ revenue','Revenue',0,1,0,-5000,'EUR','USD',0.7,'full',1.2,1.1,NULL,1.1,-5500,-5500,-1650,'');
INSERT INTO epm_gold.gold_business_disposal_journal (consolidation_group, data_area_id, fiscal_year, fiscal_period, main_account, account_name, adjustment_type, adjustment_amount, disposal_date, journal_id, line_no, account_role, deal) VALUES
('ZZG','ZZE1',2026,6,'ZZ6000','ZZ cost','disposal',-366.6666666666667,'2026-06-20','DSP-ZZG-ZZE1-2026-06-20',105,'post_disposal_pnl','ZZBD-0001'),
('ZZG','ZZE1',2026,6,'ZZ4000','ZZ revenue','disposal',1833.3333333333333,'2026-06-20','DSP-ZZG-ZZE1-2026-06-20',105,'post_disposal_pnl','ZZBD-0001');
INSERT INTO epm_gold.gold_cost_allocation_pnl (scenario_id, data_area_id, fiscal_year, fiscal_period, allocation_dimension, member, main_account, currency, booked, allocated, after, runs) VALUES
('ZZSC','ZZE1',2026,6,'dim_cost_center','ZZIT','ZZ6000','EUR',1000,-1000,0,['ZZR1']),
('ZZSC','ZZE1',2026,6,'dim_cost_center','ZZSA','ZZ6000','EUR',0,600,600,['ZZR1']),
('ZZSC','ZZE1',2026,6,'dim_cost_center','ZZOP','ZZ6999','EUR',0,400,400,['ZZR1']),
('ZZSC','ZZE1',2026,6,'dim_cost_center','ZZSA','ZZ4000','EUR',-5000,0,-5000,[]);
