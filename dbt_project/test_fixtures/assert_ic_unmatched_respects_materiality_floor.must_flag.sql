-- gate: expect assert_ic_unmatched_respects_materiality_floor flag 1
-- konsolidat#209, option B (Deepak Pai, 27 Nov 2026). Rows the test MUST flag: gold_ic_unmatched's
-- output seeded directly with a 0.4-yen row for a JPY group (floor 0.5) and a 0.6-yen row. The 0.4 row
-- is below its group's floor: 1 result. Shows the test can fail; the two_currencies build fixture
-- shows the model no longer produces such a row.
INSERT INTO epm_gold.currencies
  (currency_code, currency_name, symbol, minor_unit)
VALUES
  ('JPY', 'Yen', 'Y', 0);
INSERT INTO epm_gold.consolidation_groups
  (consolidation_group, data_area_id, entity_name, reporting_currency, materiality_floor)
VALUES
  ('ZZJ', '', 'ZZ Group J', 'JPY', 0),
  ('ZZJ', 'ZZJ1', 'ZZ Entity J1', 'JPY', 0);
INSERT INTO epm_gold.gold_ic_unmatched
  (consolidation_group, fiscal_year, fiscal_period, data_area_id, main_account, counterpart_account,
   unmatched_local_amount, unmatched_amount, reason)
VALUES
  ('ZZJ', 2026, 1, 'ZZJ1', 'ZZ1300', 'ZZ1300', 0.4, 0.4, 'no partner'),
  ('ZZJ', 2026, 2, 'ZZJ1', 'ZZ1300', 'ZZ1300', 0.6, 0.6, 'no partner');
