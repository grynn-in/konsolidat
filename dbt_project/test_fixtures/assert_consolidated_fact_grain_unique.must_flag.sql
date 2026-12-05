-- gate: expect assert_consolidated_fact_grain_unique flag 1
-- konsol#607 KA3: the grain test can fail. gold_consolidated_fact seeded straight into its scratch table (test mode
-- clones a view as a table) with one key, (ZZG1, 2025, 1, ZZ4000), twice and one other row once: 1 duplicated key.
-- The two new columns are added first: the view on main does not have them.
ALTER TABLE epm_gold.gold_consolidated_fact ADD COLUMN IF NOT EXISTS period_end_amount Float64;
ALTER TABLE epm_gold.gold_consolidated_fact ADD COLUMN IF NOT EXISTS ytd_amount Float64;
INSERT INTO epm_gold.gold_consolidated_fact
  (data_area_id, fiscal_year, fiscal_period, main_account, consolidated_amount, period_end_amount, ytd_amount)
VALUES
  ('ZZG1', 2025, 1, 'ZZ4000', -100, -100, -100),
  ('ZZG1', 2025, 1, 'ZZ4000', -100, -100, -100),
  ('ZZG1', 2025, 2, 'ZZ4000', 0, -100, -100);
