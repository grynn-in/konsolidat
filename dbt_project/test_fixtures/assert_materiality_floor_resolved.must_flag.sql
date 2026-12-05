-- gate: build gold_materiality_floor assert_materiality_floor_resolved
-- gate: expect gold_materiality_floor built
-- gate: expect assert_materiality_floor_resolved flag 3
-- konsolidat#209, option B (Deepak Pai, 27 Nov 2026): a group with no resolvable floor is named,
-- never judged at a default. Four groups, three unresolved (3 results):
--   ZZX  root row declares ZZQ, and currencies has no ZZQ row: flagged
--        ('reporting currency ZZQ has no currencies row'), its declared floor 2 notwithstanding
--   ZZB  root row declares no reporting currency: flagged
--   ZZN  entity rows only, no root row: flagged
--   ZZU  root row declares USD, which has a minor unit: resolved, not flagged
INSERT INTO epm_gold.currencies
  (currency_code, currency_name, symbol, minor_unit)
VALUES
  ('USD', 'US Dollar', '$', 2);
INSERT INTO epm_gold.consolidation_groups
  (consolidation_group, data_area_id, entity_name, reporting_currency, materiality_floor)
VALUES
  ('ZZX', '', 'ZZ Group X', 'ZZQ', 2),
  ('ZZX', 'ZZX1', 'ZZ Entity X1', 'ZZQ', 0),
  ('ZZB', '', 'ZZ Group B', '', 0),
  ('ZZB', 'ZZB1', 'ZZ Entity B1', '', 0),
  ('ZZN', 'ZZN1', 'ZZ Entity N1', 'USD', 0),
  ('ZZU', '', 'ZZ Group U', 'USD', 0),
  ('ZZU', 'ZZU1', 'ZZ Entity U1', 'USD', 0);
