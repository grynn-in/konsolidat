-- gate: expect assert_consolidated_pnl_year_closed flag 2
-- konsol#607 review fix (2 Dec 2026): completed group years whose movement-basis members' P&L was never closed.
--   ZZG1 2025 (FLAGGED, entities 'ZZE1 (Period movement)'): FY2026 follows. Members:
--     ZZE1 'Period movement', revenue ZZ4000 -100 in P1, no close: open.
--     ZZE2 'Period-end balance', closed by silver_tb_movements ('year_end_close' row in P13): not named.
--     ZZE3 'Year-to-date movement', the ERP posted its own close (+50 activity in P13): P&L nets to 0, not named.
--   ZZG1 2026: the group's last year, not completed: not named although ZZE1's 2026 P&L is open.
--   ZZG2 2025: ZZE4 'Period movement' with open P&L, but 2025 is ZZG2's last year: not named.
--   ZZG3 2024 (FLAGGED, entities 'ZZE5 (Period movement)'): ZZE5 revenue -30 in 2024 P1, FY2025 follows.
--     A balance-sheet key (ZZ1000 +30) is open too and is not P&L: it plays no part.
-- 2 results.
INSERT INTO epm_gold.gold_consolidated_trial_balance
  (consolidation_group, data_area_id, fiscal_year, fiscal_period, main_account, accounting_currency)
VALUES
  ('ZZG1', 'ZZE1', 2025, 1, 'ZZ4000', 'USD'),
  ('ZZG1', 'ZZE2', 2025, 1, 'ZZ4000', 'USD'),
  ('ZZG1', 'ZZE3', 2025, 1, 'ZZ4000', 'USD'),
  ('ZZG1', 'ZZE1', 2026, 1, 'ZZ4000', 'USD'),
  ('ZZG2', 'ZZE4', 2025, 1, 'ZZ4000', 'USD'),
  ('ZZG3', 'ZZE5', 2024, 1, 'ZZ4000', 'USD'),
  ('ZZG3', 'ZZE5', 2025, 1, 'ZZ1000', 'USD');
INSERT INTO epm_silver.silver_tb_movements
  (data_area_id, fiscal_year, fiscal_period, main_account, partner_data_area_id, amount_basis, movement_kind, source_net_amount, movement_amount)
VALUES
  ('ZZE1', 2025, 1, 'ZZ4000', '', 'Period movement', 'activity', -100, -100),
  ('ZZE1', 2025, 1, 'ZZ1000', '', 'Period movement', 'activity', 100, 100),
  ('ZZE1', 2026, 1, 'ZZ4000', '', 'Period movement', 'activity', -40, -40),
  ('ZZE2', 2025, 12, 'ZZ4000', '', 'Period-end balance', 'activity', -70, -70),
  ('ZZE2', 2025, 13, 'ZZ4000', '', 'Period-end balance', 'year_end_close', 0, 70),
  ('ZZE2', 2025, 13, 'ZZ3000', '', 'Period-end balance', 'year_end_close', -70, -70),
  ('ZZE3', 2025, 1, 'ZZ4000', '', 'Year-to-date movement', 'activity', -50, -50),
  ('ZZE3', 2025, 13, 'ZZ4000', '', 'Year-to-date movement', 'activity', 0, 50),
  ('ZZE3', 2025, 13, 'ZZ3000', '', 'Year-to-date movement', 'activity', -50, -50),
  ('ZZE4', 2025, 1, 'ZZ4000', '', 'Period movement', 'activity', -20, -20),
  ('ZZE5', 2024, 1, 'ZZ4000', '', 'Period movement', 'activity', -30, -30),
  ('ZZE5', 2024, 1, 'ZZ1000', '', 'Period movement', 'activity', 30, 30),
  ('ZZE5', 2025, 1, 'ZZ1000', '', 'Period movement', 'activity', 5, 5);
INSERT INTO epm_silver.silver_main_accounts
  (main_account_id, account_name, account_type, account_type_name, is_pnl, is_balance_sheet, is_equity, fx_method, is_posting, is_retained_earnings, uses_historical_rate)
VALUES
  ('ZZ1000', 'ZZ cash', 'Asset', 'Asset', 0, 1, 0, 'closing', 1, 0, 0),
  ('ZZ3000', 'ZZ retained earnings', 'Equity', 'Equity', 0, 1, 1, 'historical', 1, 1, 1),
  ('ZZ4000', 'ZZ revenue', 'Revenue', 'Revenue', 1, 0, 0, 'average', 1, 0, 0);
-- konsolidat#209 option B: the materiality floor is half a minor unit of the group's reporting currency (or
-- the amount's own), read from epm_gold.currencies; a currency with no row refuses the build.
INSERT INTO epm_gold.currencies
  (currency_code, currency_name, symbol, minor_unit)
VALUES
  ('USD', 'US Dollar', '$', 2);
