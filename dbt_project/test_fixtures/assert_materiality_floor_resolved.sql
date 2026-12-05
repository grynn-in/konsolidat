-- gate: build gold_materiality_floor assert_materiality_floor_resolved
-- gate: expect gold_materiality_floor built
-- gate: expect assert_materiality_floor_resolved pass
-- konsolidat#209, option B (Deepak Pai, 27 Nov 2026): every group resolves a materiality floor.
-- Three groups, three sources, all resolved (0 results):
--   ZZJ  reporting currency JPY (minor unit 0), no declared floor -> effective 0.5, 'currency minor unit'
--   ZZU  reporting currency USD (minor unit 2), no declared floor -> effective 0.005, 'currency minor unit'
--   ZZD  reporting currency USD, declared floor 1.5               -> effective 1.5, 'declared'
-- The entity rows (data_area_id set) carry no floor and are never read for it.
INSERT INTO epm_gold.currencies
  (currency_code, currency_name, symbol, minor_unit)
VALUES
  ('JPY', 'Yen', 'Y', 0),
  ('USD', 'US Dollar', '$', 2);
INSERT INTO epm_gold.consolidation_groups
  (consolidation_group, data_area_id, entity_name, reporting_currency, materiality_floor)
VALUES
  ('ZZJ', '', 'ZZ Group J', 'JPY', 0),
  ('ZZJ', 'ZZJ1', 'ZZ Entity J1', 'JPY', 0),
  ('ZZU', '', 'ZZ Group U', 'USD', 0),
  ('ZZU', 'ZZU1', 'ZZ Entity U1', 'USD', 0),
  ('ZZD', '', 'ZZ Group D', 'USD', 1.5),
  ('ZZD', 'ZZD1', 'ZZ Entity D1', 'USD', 0);
