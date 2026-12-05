-- gate: build gold_ic_unmatched assert_ic_unmatched_respects_materiality_floor
-- gate: expect gold_ic_unmatched built
-- gate: expect assert_ic_unmatched_respects_materiality_floor pass
-- konsolidat#209, option B (Deepak Pai, 27 Nov 2026): the floor is the group's, half the minor unit of
-- its reporting currency unless declared. Two groups in two currencies, each with two partnerless
-- balances on an intercompany account, one just below its floor and one just above:
--   ZZJ (JPY, minor unit 0, floor 0.5):   0.4 is a rounding residue, not listed; 0.6 is listed.
--   ZZU (USD, minor unit 2, floor 0.005): 0.004 is not listed; 0.006 is listed.
-- RED on the constant 0.005: it lists ZZJ's 0.4 (0.4 >= 0.005), and the test names that row as
-- below its group's floor. GREEN once gold_ic_unmatched reads materiality_floor(consolidation_group).
-- The must_flag companion seeds the model's output directly to show the test can fail on its own.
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
  ('ZZU', 'ZZU1', 'ZZ Entity U1', 'USD', 0);
INSERT INTO epm_staging.intercompany_accounts
  (main_account, counterpart_account, description, status)
VALUES
  ('ZZ1300', '', 'ZZ intercompany receivable', 'Published');
INSERT INTO epm_gold.gold_consolidated_trial_balance
  (consolidation_group, data_area_id, fiscal_year, fiscal_period, main_account, partner_data_area_id,
   local_amount, group_amount)
VALUES
  ('ZZJ', 'ZZJ1', 2026, 1, 'ZZ1300', '', 0.4, 0.4),
  ('ZZJ', 'ZZJ1', 2026, 2, 'ZZ1300', '', 0.6, 0.6),
  ('ZZU', 'ZZU1', 2026, 1, 'ZZ1300', '', 0.004, 0.004),
  ('ZZU', 'ZZU1', 2026, 2, 'ZZ1300', '', 0.006, 0.006);
