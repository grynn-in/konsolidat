-- gate: build gold_consolidated_fact assert_consolidated_fact_balances_hand_table
-- gate: expect gold_consolidated_fact built
-- gate: expect assert_consolidated_fact_balances_hand_table pass
-- konsol#607 review fix (2 Dec 2026, decided under the standing rule, recorded on konsol#607): the second hand table
-- of assert_consolidated_fact_balances_hand_table, group ZZG3 (expected rows in the test). A site whose TB files are
-- 'Period movement' or 'Year-to-date movement' gets no synthesized year-end close (silver_tb_movements closes
-- period-end-balance entity-years only), so nothing posts in the Closing period P13 and a P&L account's running sum
-- from inception would carry FY2025's result into FY2026. For a P&L account period_end_amount = ytd_amount.
-- FY2025 declares P1, P2 and Closing 13; FY2026 declares P1. No row is posted in P13.
--   ZZG3 ZZ4000 (revenue, is_pnl 1): 2025 P1 -100; 2026 P1 -40      -> 2026 P1 period_end -40 (not -140)
--   ZZG3 EQ_INCOME (P&L pseudo-account, not in the chart): 2025 P1 -10 -> 2026 P1 period_end 0 (not -10)
--   ZZG3 ZZ1000 (cash, is_pnl 0): 2025 P1 +100                       -> 2026 P1 period_end 100, ytd 0
-- Red on e2b0bd4 (running sum from inception for every account): 4 results, ZZ4000 and EQ_INCOME at 2026 P1.
INSERT INTO epm_staging.fiscal_periods
  (fiscal_year, fiscal_period, period_code, period_label, period_type, start_date, end_date, quarter, status)
VALUES
  (2025, 1, 'FY2025-P01', 'ZZ P1', 'Regular', '2025-01-01', '2025-01-31', 'Q1', 'Open'),
  (2025, 2, 'FY2025-P02', 'ZZ P2', 'Regular', '2025-02-01', '2025-02-28', 'Q1', 'Open'),
  (2025, 13, 'FY2025-P13', 'ZZ P13', 'Closing', '2025-12-31', '2025-12-31', 'Q4', 'Open'),
  (2026, 1, 'FY2026-P01', 'ZZ P1', 'Regular', '2026-01-01', '2026-01-31', 'Q1', 'Open');
INSERT INTO epm_gold.gold_fully_consolidated_tb
  (consolidation_group, data_area_id, fiscal_year, fiscal_period, main_account, account_name,
   reporting_currency, amount, adjustment_type, journal_id)
VALUES
  ('ZZG3', 'ZZE1', 2025, 1, 'ZZ4000', 'ZZ revenue', 'USD', -100, 'entity', ''),
  ('ZZG3', 'ZZE1', 2026, 1, 'ZZ4000', 'ZZ revenue', 'USD', -40, 'entity', ''),
  ('ZZG3', 'ZZE1', 2025, 1, 'EQ_INCOME', 'ZZ share of associate profit', 'USD', -10, 'equity_method', ''),
  ('ZZG3', 'ZZE1', 2025, 1, 'ZZ1000', 'ZZ cash', 'USD', 100, 'entity', '');
INSERT INTO epm_silver.silver_main_accounts
  (main_account_id, account_name, account_type, account_type_name, is_pnl, is_balance_sheet, is_equity, fx_method, is_posting, is_retained_earnings, uses_historical_rate)
VALUES
  ('ZZ1000', 'ZZ cash', 'Asset', 'Asset', 0, 1, 0, 'closing', 1, 0, 0),
  ('ZZ4000', 'ZZ revenue', 'Revenue', 'Revenue', 1, 0, 0, 'average', 1, 0, 0);
