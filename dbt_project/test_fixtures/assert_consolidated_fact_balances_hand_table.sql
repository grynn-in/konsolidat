-- gate: build gold_consolidated_fact assert_consolidated_fact_balances_hand_table
-- gate: expect gold_consolidated_fact built
-- gate: expect assert_consolidated_fact_balances_hand_table pass
-- konsol#607 (Deepak Pai, 27 Nov 2026), KA1: the consolidated fact with period-end and YTD measures, worked by hand
-- (the expected rows are in tests/assert_consolidated_fact_balances_hand_table.sql). gold_fully_consolidated_tb is seeded
-- directly (its own fixtures prove its layers); gold_consolidated_fact is built over it and over the declared
-- calendar below: FY2025 declares P1-P3 and Closing 13, FY2026 P1-P3. Period 0 is deliberately not declared; the
-- opening amount of ZZ1000 makes it exist.
--   ZZG1 ZZ1000: 2025 P0 +500; P1 ZZE1 +6 and ZZE2 +4; 2026 P3 +7.   ZZG1 ZZ1900: 2025 P1 +800.
--   ZZG1 ZZ4000: 2025 P1 -100; P2 entity -50 and ic_elimination +20; P13 +130; 2026 P1 -40.
--   ZZG2 ZZ4000: 2025 P1 -60, P3 +5.   ZZG2 ZZ1000: 2025 P1 +300.
INSERT INTO epm_staging.fiscal_periods
  (fiscal_year, fiscal_period, period_code, period_label, period_type, start_date, end_date, quarter, status)
VALUES
  (2025, 1, 'FY2025-P01', 'ZZ P1', 'Regular', '2025-01-01', '2025-01-31', 'Q1', 'Open'),
  (2025, 2, 'FY2025-P02', 'ZZ P2', 'Regular', '2025-02-01', '2025-02-28', 'Q1', 'Open'),
  (2025, 3, 'FY2025-P03', 'ZZ P3', 'Regular', '2025-03-01', '2025-03-31', 'Q1', 'Open'),
  (2025, 13, 'FY2025-P13', 'ZZ P13', 'Closing', '2025-12-31', '2025-12-31', 'Q4', 'Open'),
  (2026, 1, 'FY2026-P01', 'ZZ P1', 'Regular', '2026-01-01', '2026-01-31', 'Q1', 'Open'),
  (2026, 2, 'FY2026-P02', 'ZZ P2', 'Regular', '2026-02-01', '2026-02-28', 'Q1', 'Open'),
  (2026, 3, 'FY2026-P03', 'ZZ P3', 'Regular', '2026-03-01', '2026-03-31', 'Q1', 'Open');
INSERT INTO epm_gold.gold_fully_consolidated_tb
  (consolidation_group, data_area_id, fiscal_year, fiscal_period, main_account, account_name,
   reporting_currency, amount, adjustment_type, journal_id)
VALUES
  ('ZZG1', 'ZZE1', 2025, 0, 'ZZ1000', 'ZZ cash', 'USD', 500, 'entity', ''),
  ('ZZG1', 'ZZE1', 2025, 1, 'ZZ1000', 'ZZ cash', 'USD', 6, 'entity', ''),
  ('ZZG1', 'ZZE2', 2025, 1, 'ZZ1000', 'ZZ cash', 'USD', 4, 'entity', ''),
  ('ZZG1', 'ZZE1', 2026, 3, 'ZZ1000', 'ZZ cash', 'USD', 7, 'entity', ''),
  ('ZZG1', 'ZZE1', 2025, 1, 'ZZ1900', 'ZZ goodwill', 'USD', 800, 'business_combination', ''),
  ('ZZG1', 'ZZE1', 2025, 1, 'ZZ4000', 'ZZ revenue', 'USD', -100, 'entity', ''),
  ('ZZG1', 'ZZE1', 2025, 2, 'ZZ4000', 'ZZ revenue', 'USD', -50, 'entity', ''),
  ('ZZG1', 'ZZE1', 2025, 2, 'ZZ4000', 'ZZ revenue', 'USD', 20, 'ic_elimination', ''),
  ('ZZG1', 'ZZE1', 2025, 13, 'ZZ4000', 'ZZ revenue', 'USD', 130, 'entity', ''),
  ('ZZG1', 'ZZE1', 2026, 1, 'ZZ4000', 'ZZ revenue', 'USD', -40, 'entity', ''),
  ('ZZG2', 'ZZE1', 2025, 1, 'ZZ4000', 'ZZ revenue', 'USD', -60, 'entity', ''),
  ('ZZG2', 'ZZE1', 2025, 3, 'ZZ4000', 'ZZ revenue', 'USD', 5, 'entity', ''),
  ('ZZG2', 'ZZE1', 2025, 1, 'ZZ1000', 'ZZ cash', 'USD', 300, 'entity', '');
