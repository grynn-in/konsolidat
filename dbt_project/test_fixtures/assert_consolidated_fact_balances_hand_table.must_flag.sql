-- gate: expect assert_consolidated_fact_balances_hand_table flag 2
-- konsol#607 KA1: the hand table can fail. gold_consolidated_fact seeded straight into its scratch table (test mode
-- clones a view as a table) with the 28 expected rows of assert_consolidated_fact_balances_hand_table.sql, except one:
-- ZZG1 ZZ1900 2026 P3 has ytd_amount 800 (a ytd that is not restarted each fiscal year) where 0 is expected. That row
-- is expected and missing (net +1) and produced and not expected (net -1): 2 results.
-- The two new columns are added first: the view on main does not have them.
ALTER TABLE epm_gold.gold_consolidated_fact ADD COLUMN IF NOT EXISTS period_end_amount Float64;
ALTER TABLE epm_gold.gold_consolidated_fact ADD COLUMN IF NOT EXISTS ytd_amount Float64;
INSERT INTO epm_gold.gold_consolidated_fact
  (data_area_id, fiscal_year, fiscal_period, main_account, consolidated_amount, period_end_amount, ytd_amount)
VALUES
  ('ZZG1', 2025, 1, 'ZZ4000', -100, -100, -100),
  ('ZZG1', 2025, 2, 'ZZ4000', -30, -130, -130),
  ('ZZG1', 2025, 3, 'ZZ4000', 0, -130, -130),
  ('ZZG1', 2025, 13, 'ZZ4000', 130, 0, 0),
  ('ZZG1', 2026, 1, 'ZZ4000', -40, -40, -40),
  ('ZZG1', 2026, 2, 'ZZ4000', 0, -40, -40),
  ('ZZG1', 2026, 3, 'ZZ4000', 0, -40, -40),
  ('ZZG1', 2025, 1, 'ZZ1900', 800, 800, 800),
  ('ZZG1', 2025, 2, 'ZZ1900', 0, 800, 800),
  ('ZZG1', 2025, 3, 'ZZ1900', 0, 800, 800),
  ('ZZG1', 2025, 13, 'ZZ1900', 0, 800, 800),
  ('ZZG1', 2026, 1, 'ZZ1900', 0, 800, 0),
  ('ZZG1', 2026, 2, 'ZZ1900', 0, 800, 0),
  ('ZZG1', 2026, 3, 'ZZ1900', 0, 800, 800),
  ('ZZG1', 2025, 0, 'ZZ1000', 500, 500, 500),
  ('ZZG1', 2025, 1, 'ZZ1000', 10, 510, 510),
  ('ZZG1', 2025, 2, 'ZZ1000', 0, 510, 510),
  ('ZZG1', 2025, 3, 'ZZ1000', 0, 510, 510),
  ('ZZG1', 2025, 13, 'ZZ1000', 0, 510, 510),
  ('ZZG1', 2026, 1, 'ZZ1000', 0, 510, 0),
  ('ZZG1', 2026, 2, 'ZZ1000', 0, 510, 0),
  ('ZZG1', 2026, 3, 'ZZ1000', 7, 517, 7),
  ('ZZG2', 2025, 1, 'ZZ4000', -60, -60, -60),
  ('ZZG2', 2025, 2, 'ZZ4000', 0, -60, -60),
  ('ZZG2', 2025, 3, 'ZZ4000', 5, -55, -55),
  ('ZZG2', 2025, 1, 'ZZ1000', 300, 300, 300),
  ('ZZG2', 2025, 2, 'ZZ1000', 0, 300, 300),
  ('ZZG2', 2025, 3, 'ZZ1000', 0, 300, 300);
