-- gate: build gold_budget_entity_ownership gold_consolidated_budget_tb gold_budget_ownership_exits gold_budget_equity_method gold_fully_consolidated_budget assert_budget_exit_layer_hand_table
-- gate: expect gold_fully_consolidated_budget built
-- gate: expect assert_budget_exit_layer_hand_table pass
-- konsol#660 B1, task T3 (standing rule, not the product owner's pick: Q1 a, line 106 for 'none' too; Q3 a, the
-- Cycle rate set's Closing rate for P). A Business Disposal that keeps a stake books it in the budget exit journal:
-- line 106, Dr the root's retained_interest_account by retained_interest_fair_value at the Cycle set's Closing rate
-- for P; line 199 absorbs it. Each entity is held 100% 'full' until its disposal, sells 70% and keeps 30% (fair
-- value 360). Budget (USD) per entity: P1 ZZ1000 +700 / ZZ3000 -700; P1-P3 ZZ4000 -100 / ZZ1000 +100. Net assets at
-- P3: ZZ1000 1,000. Hand values (pinned in tests/assert_budget_exit_layer_hand_table.sql under var fixture_tests):
--   ZZKN 'Whole period', retained_interest_account ZZ3600:
--     ZZKA kept at 'equity' on 31 Mar (A):  P3 ZZ1000 -1,000 | ZZ3600 +360 | ZZ4970 +640; the stake stays (no P4 line).
--     ZZKE as ZZKA, fair value EUR 288:     ZZ3600 = 288 x 1.25 (ZZBUD Closing P3) = +360, not 288 x 1.00 (ZZACT).
--     ZZKK kept at 'none' (IFRS 9), the successor link ends 30 Apr: as A; no later exit (a 'none' stake is not live).
--     ZZKU as ZZKA, fair value GBP 360: no GBP rate in ZZBUD, so the whole exit posts nothing (no fallback).
--   ZZKP 'Pro-rate by days': ZZKL kept at 'equity' on 15 Mar (A2, f = 16/31):
--     P3 ZZ4000 +51.61 | ZZ1000 -1,000 | ZZ3600 +360 | ZZ4970 +588.39.
--   ZZKB, retained_interest_account blank: ZZKX as ZZKA posts nothing.
-- assert_budget_exit_treatment_declared names ZZKU and ZZKX (fixtures .retained_unrated, .retained_account_blank).
-- Red on e2d6772: no line 106 (ZZ4970 +1,000, +948.39 for ZZKL), and ZZKU / ZZKX post their exits.
CREATE TABLE IF NOT EXISTS epm_staging.business_disposals (name String, consolidation_group String, disposed_entity String, disposal_date Date, share_disposed_pct Float64, retained_interest_pct Float64, proceeds_currency String, total_proceeds Float64, ownership_period String, retained_interest_fair_value Float64 DEFAULT 0, retained_interest_currency String DEFAULT '', retained_interest_method String DEFAULT '', retained_ownership_period String DEFAULT '') ENGINE = MergeTree ORDER BY name;
INSERT INTO epm_silver.silver_main_accounts
  (main_account_id, account_name, account_type, account_type_name, is_pnl, is_balance_sheet, is_equity, fx_method, is_posting, is_retained_earnings, uses_historical_rate)
VALUES
  ('ZZ1000', 'ZZ cash', 'Asset', 'Asset', 0, 1, 0, 'closing', 1, 0, 0),
  ('ZZ3000', 'ZZ retained earnings', 'Equity', 'Equity', 0, 1, 1, 'closing', 1, 1, 0),
  ('ZZ3500', 'ZZ non-controlling interest', 'Equity', 'Equity', 0, 1, 1, 'closing', 1, 0, 0),
  ('ZZ3600', 'ZZ retained interest', 'Asset', 'Asset', 0, 1, 0, 'closing', 1, 0, 0),
  ('ZZ4000', 'ZZ revenue', 'Revenue', 'Revenue', 1, 0, 0, 'average', 1, 0, 0),
  ('ZZ4960', 'ZZ gain or loss on exit', 'Revenue', 'Revenue', 1, 0, 0, 'average', 1, 0, 0),
  ('ZZ4970', 'ZZ gain or loss on disposal', 'Revenue', 'Revenue', 1, 0, 0, 'average', 1, 0, 0);
-- The live groups table may predate these columns: add them to the scratch clone first.
ALTER TABLE epm_gold.consolidation_groups ADD COLUMN IF NOT EXISTS nci_account String DEFAULT '';
ALTER TABLE epm_gold.consolidation_groups ADD COLUMN IF NOT EXISTS disposal_gain_loss_account String DEFAULT '';
ALTER TABLE epm_gold.consolidation_groups ADD COLUMN IF NOT EXISTS partial_period_treatment String DEFAULT '';
ALTER TABLE epm_gold.consolidation_groups ADD COLUMN IF NOT EXISTS exit_gain_loss_account String DEFAULT '';
ALTER TABLE epm_gold.consolidation_groups ADD COLUMN IF NOT EXISTS budget_exit_treatment String DEFAULT '';
ALTER TABLE epm_gold.consolidation_groups ADD COLUMN IF NOT EXISTS retained_interest_account String DEFAULT '';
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
  ('GBP', 'Pound sterling', 'L', 2, -0.1),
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
-- EUR -> USD: the budget set ZZBUD closes P3 at 1.25, the actuals set ZZACT at 1.00. No GBP rate in either set.
INSERT INTO epm_staging.group_exchange_rates
  (to_currency, from_currency, fiscal_year, fiscal_period, rate_type, rate, document, rate_set)
VALUES
  ('USD', 'EUR', 2026, 3, 'Closing', 1.25, 'ZZ-GER-2026-03-BUD', 'ZZBUD'),
  ('USD', 'EUR', 2026, 3, 'Average', 1.22, 'ZZ-GER-2026-03-BUD', 'ZZBUD'),
  ('USD', 'EUR', 2026, 3, 'Closing', 1.00, 'ZZ-GER-2026-03', 'ZZACT'),
  ('USD', 'EUR', 2026, 3, 'Average', 1.00, 'ZZ-GER-2026-03', 'ZZACT');
-- konsol#348 S4-Q2 (a): the approved Cycle, with the Rate Set it declares (BUD-3).
INSERT INTO epm_staging.budget_cycles
  (name, scenario_id, fiscal_year, rate_set, as_of_date, horizon_periods)
VALUES
  ('ZZ-CY-X1', 'ZZ_PLAN_2026', 2026, 'ZZBUD', '2025-12-31', 12);
-- The budget fact as gold_spread_budget builds it.
ALTER TABLE epm_gold.gold_spread_budget ADD COLUMN IF NOT EXISTS dim_cost_center String;
ALTER TABLE epm_gold.gold_spread_budget ADD COLUMN IF NOT EXISTS dim_department String;

INSERT INTO epm_silver.silver_entity_currencies
  (data_area_id, accounting_currency)
VALUES
  ('ZZKA', 'USD'),
  ('ZZKE', 'USD'),
  ('ZZKK', 'USD'),
  ('ZZKU', 'USD'),
  ('ZZKL', 'USD'),
  ('ZZKX', 'USD');
INSERT INTO epm_gold.consolidation_groups
  (consolidation_group, data_area_id, entity_name, reporting_currency, nci_account, disposal_gain_loss_account, partial_period_treatment, exit_gain_loss_account, budget_exit_treatment, retained_interest_account)
VALUES
  ('ZZKN', '', 'ZZ Group ZZKN', 'USD', 'ZZ3500', 'ZZ4970', 'Whole period', 'ZZ4960', 'Follow ownership', 'ZZ3600'),
  ('ZZKP', '', 'ZZ Group ZZKP', 'USD', 'ZZ3500', 'ZZ4970', 'Pro-rate by days', 'ZZ4960', 'Follow ownership', 'ZZ3600'),
  ('ZZKB', '', 'ZZ Group ZZKB', 'USD', 'ZZ3500', 'ZZ4970', 'Whole period', 'ZZ4960', 'Follow ownership', ''),
  ('ZZKN', 'ZZKA', 'ZZ Entity ZZKA', 'USD', '', '', '', '', '', ''),
  ('ZZKN', 'ZZKE', 'ZZ Entity ZZKE', 'USD', '', '', '', '', '', ''),
  ('ZZKN', 'ZZKK', 'ZZ Entity ZZKK', 'USD', '', '', '', '', '', ''),
  ('ZZKN', 'ZZKU', 'ZZ Entity ZZKU', 'USD', '', '', '', '', '', ''),
  ('ZZKP', 'ZZKL', 'ZZ Entity ZZKL', 'USD', '', '', '', '', '', ''),
  ('ZZKB', 'ZZKX', 'ZZ Entity ZZKX', 'USD', '', '', '', '', '', '');
INSERT INTO epm_staging.consolidation_ancestry
  (consolidation_group, data_area_id, link_group, link_data_area_id, link_depth, depth, path, path_id, link_owner_group, link_owner_data_area_id)
VALUES
  ('ZZKN', 'ZZKA', 'ZZKN', 'ZZKA', 1, 1, 'ZZKN/ZZKA', 'ZZKN/ZZKA', 'ZZKN', ''),
  ('ZZKN', 'ZZKE', 'ZZKN', 'ZZKE', 1, 1, 'ZZKN/ZZKE', 'ZZKN/ZZKE', 'ZZKN', ''),
  ('ZZKN', 'ZZKK', 'ZZKN', 'ZZKK', 1, 1, 'ZZKN/ZZKK', 'ZZKN/ZZKK', 'ZZKN', ''),
  ('ZZKN', 'ZZKU', 'ZZKN', 'ZZKU', 1, 1, 'ZZKN/ZZKU', 'ZZKN/ZZKU', 'ZZKN', ''),
  ('ZZKP', 'ZZKL', 'ZZKP', 'ZZKL', 1, 1, 'ZZKP/ZZKL', 'ZZKP/ZZKL', 'ZZKP', ''),
  ('ZZKB', 'ZZKX', 'ZZKB', 'ZZKX', 1, 1, 'ZZKB/ZZKX', 'ZZKB/ZZKX', 'ZZKB', '');
INSERT INTO epm_staging.ownership_periods
  (consolidation_group, data_area_id, effective_date, end_date, ownership_pct, consolidation_method, owner_group, owner_data_area_id, is_disposal, disposal_date)
VALUES
  ('ZZKN', 'ZZKA', '2020-01-01', '2026-03-31', 100, 'full', 'ZZKN', '', 1, '2026-03-31'),
  ('ZZKN', 'ZZKA', '2026-04-01', '2149-06-06', 30, 'equity', 'ZZKN', '', 0, '9999-12-31'),
  ('ZZKN', 'ZZKE', '2020-01-01', '2026-03-31', 100, 'full', 'ZZKN', '', 1, '2026-03-31'),
  ('ZZKN', 'ZZKE', '2026-04-01', '2149-06-06', 30, 'equity', 'ZZKN', '', 0, '9999-12-31'),
  ('ZZKN', 'ZZKK', '2020-01-01', '2026-03-31', 100, 'full', 'ZZKN', '', 1, '2026-03-31'),
  ('ZZKN', 'ZZKK', '2026-04-01', '2026-04-30', 30, 'none', 'ZZKN', '', 0, '9999-12-31'),
  ('ZZKN', 'ZZKU', '2020-01-01', '2026-03-31', 100, 'full', 'ZZKN', '', 1, '2026-03-31'),
  ('ZZKN', 'ZZKU', '2026-04-01', '2149-06-06', 30, 'equity', 'ZZKN', '', 0, '9999-12-31'),
  ('ZZKP', 'ZZKL', '2020-01-01', '2026-03-15', 100, 'full', 'ZZKP', '', 1, '2026-03-15'),
  ('ZZKP', 'ZZKL', '2026-03-16', '2149-06-06', 30, 'equity', 'ZZKP', '', 0, '9999-12-31'),
  ('ZZKB', 'ZZKX', '2020-01-01', '2026-03-31', 100, 'full', 'ZZKB', '', 1, '2026-03-31'),
  ('ZZKB', 'ZZKX', '2026-04-01', '2149-06-06', 30, 'equity', 'ZZKB', '', 0, '9999-12-31');
INSERT INTO epm_gold.gold_spread_budget
  (scenario_id, cycle, data_area_id, fiscal_year, fiscal_period, main_account, dim_cost_center, dim_department, layer, currency, annual_amount, spread_profile_id, profile_name, period_weight, period_amount, submitted_by)
VALUES
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZKA', 2026, 1, 'ZZ1000', '', '', 'base', 'USD', 800, 'manual', 'Manual (as-entered)', 1, 800, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZKA', 2026, 1, 'ZZ3000', '', '', 'base', 'USD', -700, 'manual', 'Manual (as-entered)', 1, -700, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZKA', 2026, 1, 'ZZ4000', '', '', 'base', 'USD', -100, 'manual', 'Manual (as-entered)', 1, -100, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZKA', 2026, 2, 'ZZ1000', '', '', 'base', 'USD', 100, 'manual', 'Manual (as-entered)', 1, 100, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZKA', 2026, 2, 'ZZ4000', '', '', 'base', 'USD', -100, 'manual', 'Manual (as-entered)', 1, -100, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZKA', 2026, 3, 'ZZ1000', '', '', 'base', 'USD', 100, 'manual', 'Manual (as-entered)', 1, 100, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZKA', 2026, 3, 'ZZ4000', '', '', 'base', 'USD', -100, 'manual', 'Manual (as-entered)', 1, -100, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZKE', 2026, 1, 'ZZ1000', '', '', 'base', 'USD', 800, 'manual', 'Manual (as-entered)', 1, 800, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZKE', 2026, 1, 'ZZ3000', '', '', 'base', 'USD', -700, 'manual', 'Manual (as-entered)', 1, -700, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZKE', 2026, 1, 'ZZ4000', '', '', 'base', 'USD', -100, 'manual', 'Manual (as-entered)', 1, -100, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZKE', 2026, 2, 'ZZ1000', '', '', 'base', 'USD', 100, 'manual', 'Manual (as-entered)', 1, 100, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZKE', 2026, 2, 'ZZ4000', '', '', 'base', 'USD', -100, 'manual', 'Manual (as-entered)', 1, -100, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZKE', 2026, 3, 'ZZ1000', '', '', 'base', 'USD', 100, 'manual', 'Manual (as-entered)', 1, 100, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZKE', 2026, 3, 'ZZ4000', '', '', 'base', 'USD', -100, 'manual', 'Manual (as-entered)', 1, -100, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZKK', 2026, 1, 'ZZ1000', '', '', 'base', 'USD', 800, 'manual', 'Manual (as-entered)', 1, 800, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZKK', 2026, 1, 'ZZ3000', '', '', 'base', 'USD', -700, 'manual', 'Manual (as-entered)', 1, -700, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZKK', 2026, 1, 'ZZ4000', '', '', 'base', 'USD', -100, 'manual', 'Manual (as-entered)', 1, -100, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZKK', 2026, 2, 'ZZ1000', '', '', 'base', 'USD', 100, 'manual', 'Manual (as-entered)', 1, 100, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZKK', 2026, 2, 'ZZ4000', '', '', 'base', 'USD', -100, 'manual', 'Manual (as-entered)', 1, -100, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZKK', 2026, 3, 'ZZ1000', '', '', 'base', 'USD', 100, 'manual', 'Manual (as-entered)', 1, 100, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZKK', 2026, 3, 'ZZ4000', '', '', 'base', 'USD', -100, 'manual', 'Manual (as-entered)', 1, -100, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZKU', 2026, 1, 'ZZ1000', '', '', 'base', 'USD', 800, 'manual', 'Manual (as-entered)', 1, 800, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZKU', 2026, 1, 'ZZ3000', '', '', 'base', 'USD', -700, 'manual', 'Manual (as-entered)', 1, -700, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZKU', 2026, 1, 'ZZ4000', '', '', 'base', 'USD', -100, 'manual', 'Manual (as-entered)', 1, -100, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZKU', 2026, 2, 'ZZ1000', '', '', 'base', 'USD', 100, 'manual', 'Manual (as-entered)', 1, 100, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZKU', 2026, 2, 'ZZ4000', '', '', 'base', 'USD', -100, 'manual', 'Manual (as-entered)', 1, -100, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZKU', 2026, 3, 'ZZ1000', '', '', 'base', 'USD', 100, 'manual', 'Manual (as-entered)', 1, 100, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZKU', 2026, 3, 'ZZ4000', '', '', 'base', 'USD', -100, 'manual', 'Manual (as-entered)', 1, -100, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZKL', 2026, 1, 'ZZ1000', '', '', 'base', 'USD', 800, 'manual', 'Manual (as-entered)', 1, 800, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZKL', 2026, 1, 'ZZ3000', '', '', 'base', 'USD', -700, 'manual', 'Manual (as-entered)', 1, -700, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZKL', 2026, 1, 'ZZ4000', '', '', 'base', 'USD', -100, 'manual', 'Manual (as-entered)', 1, -100, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZKL', 2026, 2, 'ZZ1000', '', '', 'base', 'USD', 100, 'manual', 'Manual (as-entered)', 1, 100, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZKL', 2026, 2, 'ZZ4000', '', '', 'base', 'USD', -100, 'manual', 'Manual (as-entered)', 1, -100, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZKL', 2026, 3, 'ZZ1000', '', '', 'base', 'USD', 100, 'manual', 'Manual (as-entered)', 1, 100, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZKL', 2026, 3, 'ZZ4000', '', '', 'base', 'USD', -100, 'manual', 'Manual (as-entered)', 1, -100, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZKX', 2026, 1, 'ZZ1000', '', '', 'base', 'USD', 800, 'manual', 'Manual (as-entered)', 1, 800, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZKX', 2026, 1, 'ZZ3000', '', '', 'base', 'USD', -700, 'manual', 'Manual (as-entered)', 1, -700, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZKX', 2026, 1, 'ZZ4000', '', '', 'base', 'USD', -100, 'manual', 'Manual (as-entered)', 1, -100, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZKX', 2026, 2, 'ZZ1000', '', '', 'base', 'USD', 100, 'manual', 'Manual (as-entered)', 1, 100, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZKX', 2026, 2, 'ZZ4000', '', '', 'base', 'USD', -100, 'manual', 'Manual (as-entered)', 1, -100, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZKX', 2026, 3, 'ZZ1000', '', '', 'base', 'USD', 100, 'manual', 'Manual (as-entered)', 1, 100, ''),
  ('ZZ_PLAN_2026', 'ZZ-CY-X1', 'ZZKX', 2026, 3, 'ZZ4000', '', '', 'base', 'USD', -100, 'manual', 'Manual (as-entered)', 1, -100, '');
INSERT INTO epm_staging.business_disposals
  (name, consolidation_group, disposed_entity, disposal_date, share_disposed_pct, retained_interest_pct, proceeds_currency, total_proceeds, ownership_period, retained_interest_method, retained_interest_fair_value, retained_interest_currency, retained_ownership_period)
VALUES
  ('BD-ZZKN-ZZKA-2026-03-31', 'ZZKN', 'ZZKA', '2026-03-31', 70, 30, 'USD', 840, 'ZZ-OP-ZZKA', 'equity', 360, 'USD', 'ZZ-OP-ZZKA-2'),
  ('BD-ZZKN-ZZKE-2026-03-31', 'ZZKN', 'ZZKE', '2026-03-31', 70, 30, 'USD', 840, 'ZZ-OP-ZZKE', 'equity', 288, 'EUR', 'ZZ-OP-ZZKE-2'),
  ('BD-ZZKN-ZZKK-2026-03-31', 'ZZKN', 'ZZKK', '2026-03-31', 70, 30, 'USD', 840, 'ZZ-OP-ZZKK', 'none', 360, 'USD', 'ZZ-OP-ZZKK-2'),
  ('BD-ZZKN-ZZKU-2026-03-31', 'ZZKN', 'ZZKU', '2026-03-31', 70, 30, 'USD', 840, 'ZZ-OP-ZZKU', 'equity', 360, 'GBP', 'ZZ-OP-ZZKU-2'),
  ('BD-ZZKP-ZZKL-2026-03-15', 'ZZKP', 'ZZKL', '2026-03-15', 70, 30, 'USD', 840, 'ZZ-OP-ZZKL', 'equity', 360, 'USD', 'ZZ-OP-ZZKL-2'),
  ('BD-ZZKB-ZZKX-2026-03-31', 'ZZKB', 'ZZKX', '2026-03-31', 70, 30, 'USD', 840, 'ZZ-OP-ZZKX', 'equity', 360, 'USD', 'ZZ-OP-ZZKX-2');
