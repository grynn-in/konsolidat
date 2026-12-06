-- gate: build gold_cost_allocation_group_pnl assert_cost_allocation_group_pnl_expected_values assert_cost_allocation_group_pnl_conserved assert_cost_allocation_group_pnl_booked_ties_to_ctb assert_cost_allocation_group_pnl_entity_resolved assert_cost_allocation_group_pnl_excluded_named assert_cost_allocation_group_pnl_member_on_own_dimension
-- gate: expect gold_cost_allocation_group_pnl built
-- gate: expect assert_cost_allocation_group_pnl_expected_values pass
-- gate: expect assert_cost_allocation_group_pnl_conserved pass
-- gate: expect assert_cost_allocation_group_pnl_booked_ties_to_ctb pass
-- gate: expect assert_cost_allocation_group_pnl_entity_resolved pass
-- gate: expect assert_cost_allocation_group_pnl_excluded_named pass
-- gate: expect assert_cost_allocation_group_pnl_member_on_own_dimension pass
-- konsol#269 option E final stage, the clean built fixture: the group view's hand table.
-- Group ZZG presents in USD; actual scenario ZZSC; 2026 P1; runs on dim_cost_center.
-- ZZE1 books in EUR, full at 70% (share 1.0), Average 1.1, Closing 1.2: run ZZR1 moves IT's
-- 1,000 on ZZ6000 to Sales 600 (on ZZ6000) and Ops 400 on ZZ6999, a declared allocation account
-- with no trial balance row (so no CTB row: the view takes the entity-period Average rate, as
-- the chart declares ZZ6999 at average). Revenue ZZ4000 at Sales -5,000 and ZZ7000 (a P&L
-- account declared at closing) at Ops 100 are untouched; the CTB carries ZZ7000 at 1.2.
-- ZZE2 books in USD, proportional at 50% (share 0.5), rates 1.0: run ZZR2 moves IT's 400 on
-- ZZ6000 to Ops; revenue ZZ4000 at Sales -2,000.
-- Expected (USD): ZZE1 IT/ZZ6000 1,100 -1,100 0; Sales/ZZ6000 0 660 660; Ops/ZZ6999 0 440 440
-- (entity_period); Sales/ZZ4000 -5,500; Ops/ZZ7000 120 at 1.2. ZZE2 IT/ZZ6000 200 -200 0;
-- Ops/ZZ6000 0 200 200; Sales/ZZ4000 -1,000. Both slices conserve, booked ties to the CTB's
-- group_amount on every account the CTB holds, nothing is unresolved or excluded, and the
-- member sits on its own dimension column. Runs again at zero dimensions (fixture_gate.py
-- ZERO_DIM_FIXTURES): the table then has no dimension column and still builds.
-- The CTB and ownership rows are seeded as the consolidation chain writes them (the chain
-- itself is pinned by its own fixtures); the model's other input is the chart.
-- tables epm_staging.fiscal_periods epm_gold.gold_acquisition_adjustments epm_gold.gold_business_disposal_journal epm_gold.gold_trial_balance_by_partner (the model reads the deal journals and the close mark; empty here, so period_fraction is 1.0 and nothing closes)
INSERT INTO epm_gold.scenario_definitions (scenario_id, scenario_name, scenario_type, is_active) VALUES
('ZZSC','ZZ actual','actual',1);
INSERT INTO epm_gold.consolidation_groups (consolidation_group, data_area_id, entity_name, reporting_currency) VALUES
('ZZG','','ZZ Group','USD'),
('ZZG','ZZE1','ZZ E1','USD'),
('ZZG','ZZE2','ZZ E2','USD');
INSERT INTO epm_silver.silver_main_accounts (main_account_id, account_name, is_pnl, is_balance_sheet, fx_method) VALUES
('ZZ6000','ZZ cost',1,0,'average'),
('ZZ6999','ZZ allocated cost',1,0,'average'),
('ZZ4000','ZZ revenue',1,0,'average'),
('ZZ7000','ZZ cost at closing',1,0,'closing'),
('ZZ3100','ZZ equity',0,1,'historical');
INSERT INTO epm_gold.gold_entity_ownership (consolidation_group, data_area_id, fiscal_year, fiscal_period, period_date, chain_depth, owner_group, has_complete_chain, outside_ownership_window, effective_ownership_pct, direct_ownership_pct, consolidation_method) VALUES
('ZZG','ZZE1',2026,1,'2026-01-31',1,'ZZG',1,0,0.7,0.7,'full'),
('ZZG','ZZE2',2026,1,'2026-01-31',1,'ZZG',1,0,0.5,0.5,'proportional');
INSERT INTO epm_gold.gold_consolidated_trial_balance (consolidation_group, data_area_id, fiscal_year, fiscal_period, main_account, account_name, account_type_name, is_balance_sheet, is_pnl, is_equity, local_amount, accounting_currency, reporting_currency, ownership_pct, consolidation_method, closing_rate, average_rate, historical_equity_rate, translation_rate, translated_amount, group_amount, nci_amount, partner_data_area_id) VALUES
('ZZG','ZZE1',2026,1,'ZZ6000','ZZ cost','Expense',0,1,0,1000,'EUR','USD',0.7,'full',1.2,1.1,NULL,1.1,1100,1100,330,''),
('ZZG','ZZE1',2026,1,'ZZ4000','ZZ revenue','Revenue',0,1,0,-5000,'EUR','USD',0.7,'full',1.2,1.1,NULL,1.1,-5500,-5500,-1650,''),
('ZZG','ZZE1',2026,1,'ZZ7000','ZZ cost at closing','Expense',0,1,0,100,'EUR','USD',0.7,'full',1.2,1.1,NULL,1.2,120,120,36,''),
('ZZG','ZZE2',2026,1,'ZZ6000','ZZ cost','Expense',0,1,0,400,'USD','USD',0.5,'proportional',1,1,NULL,1,400,200,0,''),
('ZZG','ZZE2',2026,1,'ZZ4000','ZZ revenue','Revenue',0,1,0,-2000,'USD','USD',0.5,'proportional',1,1,NULL,1,-2000,-1000,0,'');
INSERT INTO epm_gold.gold_cost_allocation_pnl (scenario_id, data_area_id, fiscal_year, fiscal_period, allocation_dimension, member, main_account, currency, booked, allocated, after, runs) VALUES
('ZZSC','ZZE1',2026,1,'dim_cost_center','ZZIT','ZZ6000','EUR',1000,-1000,0,['ZZR1']),
('ZZSC','ZZE1',2026,1,'dim_cost_center','ZZSA','ZZ6000','EUR',0,600,600,['ZZR1']),
('ZZSC','ZZE1',2026,1,'dim_cost_center','ZZOP','ZZ6999','EUR',0,400,400,['ZZR1']),
('ZZSC','ZZE1',2026,1,'dim_cost_center','ZZSA','ZZ4000','EUR',-5000,0,-5000,[]),
('ZZSC','ZZE1',2026,1,'dim_cost_center','ZZOP','ZZ7000','EUR',100,0,100,[]),
('ZZSC','ZZE2',2026,1,'dim_cost_center','ZZIT','ZZ6000','USD',400,-400,0,['ZZR2']),
('ZZSC','ZZE2',2026,1,'dim_cost_center','ZZOP','ZZ6000','USD',0,400,400,['ZZR2']),
('ZZSC','ZZE2',2026,1,'dim_cost_center','ZZSA','ZZ4000','USD',-2000,0,-2000,[]);
