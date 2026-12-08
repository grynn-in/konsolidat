-- gate: build gold_budget_entity_ownership gold_consolidated_budget_tb gold_budget_ownership_exits gold_budget_equity_method gold_fully_consolidated_budget assert_budget_exit_layer_hand_table
-- gate: expect gold_fully_consolidated_budget built
-- gate: expect assert_budget_exit_layer_hand_table pass
-- assert_budget_exit_layer_hand_table (konsol#552 D7): must PASS. Pins every ownership_exit line of
-- gold_fully_consolidated_budget to a hand value, where assert_budget_exit_derecognises_carried only proves the
-- carried balances net to zero. Two exits in group ZZXG (USD), Cycle ZZ-CY-X1, layer base, Rate Set ZZBUD:
--   ZZXE (EUR), full 70%, a bare exit, end 2026-03-31, P = FY2026 P3: the full_70pct data of
--   assert_budget_exit_derecognises_carried (header there): ZZ1000 -1,750 | ZZ2000 +125 | UNBALANCED -120 |
--   CTA +124.60 | ZZ3500 +523.50 | ZZ4960 +1,096.90.
--   ZZXD (EUR), full 100%, ended by a full Business Disposal dated 2026-02-28 (retained interest 0), exit kind
--   'disposal', P = FY2026 P2. Budget (EUR): P1 ZZ1000 +200, ZZ4000 -200; P2 ZZ1000 +100, ZZ4000 -100 (L = 0).
--   Carried through P2 (USD): ZZ1000 300 x 1.20 = 360; P&L at Average -200 x 1.10 - 100 x 1.15 = -335;
--   CTA = -(360 - 335) = -25. No NCI (100%), no UNBALANCED. Lines: ZZ1000 -360 | CTA +25 |
--   ZZ4970 +335, the disposal_gain_loss_account (not the exit account ZZ4960).
-- ZZXD is the case no other fixture covers: a disposal exit.
INSERT INTO epm_silver.silver_main_accounts
  (main_account_id, account_name, account_type, account_type_name, is_pnl, is_balance_sheet, is_equity, fx_method, is_posting, is_retained_earnings, uses_historical_rate)
VALUES
  ('ZZ1000', 'ZZ cash', 'Asset', 'Asset', 0, 1, 0, 'closing', 1, 0, 0),
  ('ZZ2000', 'ZZ payables', 'Liability', 'Liability', 0, 1, 0, 'closing', 1, 0, 0),
  ('ZZ3000', 'ZZ retained earnings', 'Equity', 'Equity', 0, 1, 1, 'closing', 1, 1, 0),
  ('ZZ3500', 'ZZ non-controlling interest', 'Equity', 'Equity', 0, 1, 1, 'closing', 1, 0, 0),
  ('ZZ4000', 'ZZ revenue', 'Revenue', 'Revenue', 1, 0, 0, 'average', 1, 0, 0),
  ('ZZ4960', 'ZZ gain or loss on exit', 'Revenue', 'Revenue', 1, 0, 0, 'average', 1, 0, 0),
  ('ZZ4970', 'ZZ gain or loss on disposal', 'Revenue', 'Revenue', 1, 0, 0, 'average', 1, 0, 0),
  ('ZZ5000', 'ZZ cost', 'Expense', 'Expense', 1, 0, 0, 'average', 1, 0, 0);
INSERT INTO epm_silver.silver_entity_currencies
  (data_area_id, accounting_currency)
VALUES
  ('ZZXE', 'EUR'),
  ('ZZXD', 'EUR');
-- The live groups table may predate these columns: add them to the scratch clone first.
ALTER TABLE epm_gold.consolidation_groups ADD COLUMN IF NOT EXISTS nci_account String DEFAULT '';
ALTER TABLE epm_gold.consolidation_groups ADD COLUMN IF NOT EXISTS disposal_gain_loss_account String DEFAULT '';
ALTER TABLE epm_gold.consolidation_groups ADD COLUMN IF NOT EXISTS partial_period_treatment String DEFAULT '';
ALTER TABLE epm_gold.consolidation_groups ADD COLUMN IF NOT EXISTS exit_gain_loss_account String DEFAULT '';
ALTER TABLE epm_gold.consolidation_groups ADD COLUMN IF NOT EXISTS budget_exit_treatment String DEFAULT '';
INSERT INTO epm_gold.consolidation_groups
  (consolidation_group, data_area_id, entity_name, reporting_currency, nci_account, disposal_gain_loss_account, partial_period_treatment, exit_gain_loss_account, budget_exit_treatment)
VALUES
  ('ZZXG', '', 'ZZ Group', 'USD', 'ZZ3500', 'ZZ4970', 'Whole period', 'ZZ4960', 'Follow ownership'),
  ('ZZXG', 'ZZXE', 'ZZ Entity', 'USD', '', '', '', '', ''),
  ('ZZXG', 'ZZXD', 'ZZ Disposed Entity', 'USD', '', '', '', '', '');
INSERT INTO epm_staging.consolidation_ancestry
  (consolidation_group, data_area_id, link_group, link_data_area_id, link_depth, depth, path, path_id, link_owner_group, link_owner_data_area_id)
VALUES
  ('ZZXG', 'ZZXE', 'ZZXG', 'ZZXE', 1, 1, 'ZZXG/ZZXE', 'ZZXG/ZZXE', 'ZZXG', ''),
  ('ZZXG', 'ZZXD', 'ZZXG', 'ZZXD', 1, 1, 'ZZXG/ZZXD', 'ZZXG/ZZXD', 'ZZXG', '');
INSERT INTO epm_staging.ownership_periods
  (consolidation_group, data_area_id, effective_date, end_date, ownership_pct, consolidation_method, owner_group, owner_data_area_id, is_disposal, disposal_date)
VALUES
  ('ZZXG', 'ZZXE', '2020-01-01', '2026-03-31', 70, 'full', 'ZZXG', '', 0, '2149-06-06'),
  ('ZZXG', 'ZZXD', '2020-01-01', '2026-02-28', 100, 'full', 'ZZXG', '', 1, '2026-02-28');
-- The full Business Disposal that ends ZZXD's link (retained interest 0): ended_by_disposal, so the exit is kind 'disposal'.
INSERT INTO epm_staging.business_disposals
  (name, consolidation_group, disposed_entity, disposal_date, share_disposed_pct, retained_interest_pct, proceeds_currency, total_proceeds, ownership_period)
VALUES
  ('BD-ZZXG-ZZXD-2026-02-28', 'ZZXG', 'ZZXD', '2026-02-28', 100, 0, 'USD', 500, 'ZZ-OP-ZZXD-1');
INSERT INTO epm_staging.fiscal_periods
  (fiscal_year, fiscal_period, period_code, period_label, period_type, start_date, end_date, quarter, status)
VALUES
  (2026, 1, 'FY2026-P01', 'Jan 2026', 'Regular', '2026-01-01', '2026-01-31', 'Q1', 'Open'),
  (2026, 2, 'FY2026-P02', 'Feb 2026', 'Regular', '2026-02-01', '2026-02-28', 'Q1', 'Open'),
  (2026, 3, 'FY2026-P03', 'Mar 2026', 'Regular', '2026-03-01', '2026-03-31', 'Q1', 'Open'),
  (2026, 4, 'FY2026-P04', 'Apr 2026', 'Regular', '2026-04-01', '2026-04-30', 'Q2', 'Open'),
  (2026, 5, 'FY2026-P05', 'May 2026', 'Regular', '2026-05-01', '2026-05-31', 'Q2', 'Open'),
  (2026, 6, 'FY2026-P06', 'Jun 2026', 'Regular', '2026-06-01', '2026-06-30', 'Q2', 'Open');
INSERT INTO epm_gold.currencies
  (currency_code, currency_name, symbol, minor_unit, usd_log10)
VALUES
  ('EUR', 'Euro', 'E', 2, -0.05),
  ('USD', 'US Dollar', '$', 2, 0);
-- konsol#348 S4-Q7 (a): the one Rate Set flagged Is Actuals, and the budget's set.
INSERT INTO epm_staging.rate_sets
  (rate_set, label, is_actuals)
VALUES
  ('ZZACT', 'ZZ actuals', 1),
  ('ZZBUD', 'ZZ budget 2026', 0);
-- The live rate tables may predate konsol#348's rate_set: add it to the scratch clones first.
ALTER TABLE epm_staging.group_exchange_rates ADD COLUMN IF NOT EXISTS rate_set String;
ALTER TABLE epm_staging.historical_equity_rates ADD COLUMN IF NOT EXISTS to_currency LowCardinality(String);
ALTER TABLE epm_staging.historical_equity_rates ADD COLUMN IF NOT EXISTS rate_set String;
INSERT INTO epm_staging.group_exchange_rates
  (to_currency, from_currency, fiscal_year, fiscal_period, rate_type, rate, document, rate_set)
VALUES
  ('USD', 'EUR', 2026, 1, 'Closing', 1.10, 'ZZ-GER-2026-01-BUD', 'ZZBUD'),
  ('USD', 'EUR', 2026, 1, 'Average', 1.10, 'ZZ-GER-2026-01-BUD', 'ZZBUD'),
  ('USD', 'EUR', 2026, 2, 'Closing', 1.20, 'ZZ-GER-2026-02-BUD', 'ZZBUD'),
  ('USD', 'EUR', 2026, 2, 'Average', 1.15, 'ZZ-GER-2026-02-BUD', 'ZZBUD'),
  ('USD', 'EUR', 2026, 3, 'Closing', 1.25, 'ZZ-GER-2026-03-BUD', 'ZZBUD'),
  ('USD', 'EUR', 2026, 3, 'Average', 1.22, 'ZZ-GER-2026-03-BUD', 'ZZBUD'),
  ('USD', 'EUR', 2026, 4, 'Closing', 1.30, 'ZZ-GER-2026-04-BUD', 'ZZBUD'),
  ('USD', 'EUR', 2026, 4, 'Average', 1.30, 'ZZ-GER-2026-04-BUD', 'ZZBUD'),
  ('USD', 'EUR', 2026, 5, 'Closing', 1.30, 'ZZ-GER-2026-05-BUD', 'ZZBUD'),
  ('USD', 'EUR', 2026, 5, 'Average', 1.30, 'ZZ-GER-2026-05-BUD', 'ZZBUD'),
  ('USD', 'EUR', 2026, 6, 'Closing', 1.30, 'ZZ-GER-2026-06-BUD', 'ZZBUD'),
  ('USD', 'EUR', 2026, 6, 'Average', 1.30, 'ZZ-GER-2026-06-BUD', 'ZZBUD'),
  ('USD', 'EUR', 2026, 1, 'Closing', 1.00, 'ZZ-GER-2026-01', 'ZZACT'),
  ('USD', 'EUR', 2026, 1, 'Average', 1.00, 'ZZ-GER-2026-01', 'ZZACT'),
  ('USD', 'EUR', 2026, 2, 'Closing', 1.00, 'ZZ-GER-2026-02', 'ZZACT'),
  ('USD', 'EUR', 2026, 2, 'Average', 1.00, 'ZZ-GER-2026-02', 'ZZACT'),
  ('USD', 'EUR', 2026, 3, 'Closing', 1.00, 'ZZ-GER-2026-03', 'ZZACT'),
  ('USD', 'EUR', 2026, 3, 'Average', 1.00, 'ZZ-GER-2026-03', 'ZZACT'),
  ('USD', 'EUR', 2026, 4, 'Closing', 1.00, 'ZZ-GER-2026-04', 'ZZACT'),
  ('USD', 'EUR', 2026, 4, 'Average', 1.00, 'ZZ-GER-2026-04', 'ZZACT'),
  ('USD', 'EUR', 2026, 5, 'Closing', 1.00, 'ZZ-GER-2026-05', 'ZZACT'),
  ('USD', 'EUR', 2026, 5, 'Average', 1.00, 'ZZ-GER-2026-05', 'ZZACT'),
  ('USD', 'EUR', 2026, 6, 'Closing', 1.00, 'ZZ-GER-2026-06', 'ZZACT'),
  ('USD', 'EUR', 2026, 6, 'Average', 1.00, 'ZZ-GER-2026-06', 'ZZACT');
-- konsol#348 S4-Q2 (a): the approved Cycle, with the Rate Set it declares (BUD-3).
INSERT INTO epm_staging.budget_cycles
  (name, scenario_id, fiscal_year, rate_set, as_of_date, horizon_periods)
VALUES
  ('ZZ-CY-X1', 'ZZ_PLAN_2026', 2026, 'ZZBUD', '2025-12-31', 12);
-- The budget fact as gold_spread_budget builds it.
ALTER TABLE epm_gold.gold_spread_budget ADD COLUMN IF NOT EXISTS dim_cost_center String;
ALTER TABLE epm_gold.gold_spread_budget ADD COLUMN IF NOT EXISTS dim_department String;
INSERT INTO epm_gold.gold_spread_budget
  (scenario_id, cycle, data_area_id, fiscal_year, fiscal_period, main_account, dim_cost_center, dim_department, layer, currency, annual_amount, spread_profile_id, profile_name, period_weight, period_amount, submitted_by)
VALUES
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZXE', 2026, 1, 'ZZ1000', '', '', 'base', 'EUR', 1000, 'manual', 'Manual (as-entered)', 1, 1000, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZXE', 2026, 1, 'ZZ4000', '', '', 'base', 'EUR', -1000, 'manual', 'Manual (as-entered)', 1, -1000, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZXE', 2026, 2, 'ZZ1000', '', '', 'base', 'EUR', 300, 'manual', 'Manual (as-entered)', 1, 300, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZXE', 2026, 2, 'ZZ2000', '', '', 'base', 'EUR', -100, 'manual', 'Manual (as-entered)', 1, -100, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZXE', 2026, 2, 'ZZ4000', '', '', 'base', 'EUR', -500, 'manual', 'Manual (as-entered)', 1, -500, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZXE', 2026, 2, 'ZZ5000', '', '', 'base', 'EUR', 200, 'manual', 'Manual (as-entered)', 1, 200, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZXE', 2026, 3, 'ZZ1000', '', '', 'base', 'EUR', 100, 'manual', 'Manual (as-entered)', 1, 100, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZXE', 2026, 3, 'ZZ4000', '', '', 'base', 'EUR', -200, 'manual', 'Manual (as-entered)', 1, -200, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZXE', 2026, 3, 'ZZ5000', '', '', 'base', 'EUR', 100, 'manual', 'Manual (as-entered)', 1, 100, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZXE', 2026, 4, 'ZZ1000', '', '', 'base', 'EUR', 50, 'manual', 'Manual (as-entered)', 1, 50, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZXE', 2026, 4, 'ZZ4000', '', '', 'base', 'EUR', -50, 'manual', 'Manual (as-entered)', 1, -50, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZXD', 2026, 1, 'ZZ1000', '', '', 'base', 'EUR', 200, 'manual', 'Manual (as-entered)', 1, 200, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZXD', 2026, 1, 'ZZ4000', '', '', 'base', 'EUR', -200, 'manual', 'Manual (as-entered)', 1, -200, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZXD', 2026, 2, 'ZZ1000', '', '', 'base', 'EUR', 100, 'manual', 'Manual (as-entered)', 1, 100, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZXD', 2026, 2, 'ZZ4000', '', '', 'base', 'EUR', -100, 'manual', 'Manual (as-entered)', 1, -100, '');
