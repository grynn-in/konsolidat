-- gate: expect assert_disposal_gain_loss_exists flag 1 cause=no_retained_interest_line
-- konsolidat#310 K2.3 review round 2, finding 2: the test's second branch, a posted disposal that keeps a stake with
-- no line 106. gold_business_disposal_journal cannot reach that state (its `disposals` filter posts nothing unless the
-- retained account is declared and the stake's currency is rated), so this fixture seeds the journal relation directly,
-- as it would read if that filter were lost. ZZRG (USD) sells 70% of ZZRA on 2026-02-28 and keeps 30% at a fair value
-- of 360 USD; the journal posts lines 0, 103, 111 and 199 and no line 106. One row, cause no_retained_interest_line.
-- Red on a temporary revert of the code it pins: with the second branch deleted the test PASSes.
CREATE TABLE IF NOT EXISTS epm_staging.business_disposals (name String, consolidation_group String, disposed_entity String, disposal_date Date, share_disposed_pct Float64, retained_interest_pct Float64, proceeds_currency String, total_proceeds Float64, ownership_period String, retained_interest_fair_value Float64 DEFAULT 0, retained_interest_currency String DEFAULT '', retained_interest_method String DEFAULT '', retained_ownership_period String DEFAULT '') ENGINE = MergeTree ORDER BY name;
INSERT INTO epm_gold.consolidation_groups
  (consolidation_group, data_area_id, entity_name, reporting_currency)
VALUES
  ('ZZRG', '', 'ZZ Retained Group', 'USD'),
  ('ZZRG', 'ZZRA', 'ZZ Retained A', 'USD');
INSERT INTO epm_staging.business_disposals
  (name, consolidation_group, disposed_entity, disposal_date, share_disposed_pct, retained_interest_pct, proceeds_currency, total_proceeds, ownership_period, retained_interest_method, retained_interest_fair_value, retained_interest_currency, retained_ownership_period)
VALUES
  ('BD-ZZRG-ZZRA-2026-02-28', 'ZZRG', 'ZZRA', '2026-02-28', 70, 30, 'USD', 840, 'ZZ-OP-ZZRA', 'equity', 360, 'USD', 'ZZ-OP-ZZRA-2');
INSERT INTO epm_gold.gold_business_disposal_journal
  (consolidation_group, data_area_id, fiscal_year, fiscal_period, main_account, account_name, adjustment_type, adjustment_amount, disposal_date, journal_id, line_no, account_role, deal)
VALUES
  ('ZZRG', 'ZZRA', 2026, 2, 'ZZ1100', 'ZZ receivables', 'disposal', -1250, '2026-02-28', 'DSP-ZZRG-ZZRA-2026-02-28', 0, 'carried', 'BD-ZZRG-ZZRA-2026-02-28'),
  ('ZZRG', 'ZZRA', 2026, 2, 'ZZ2100', 'ZZ payables', 'disposal', 250, '2026-02-28', 'DSP-ZZRG-ZZRA-2026-02-28', 0, 'carried', 'BD-ZZRG-ZZRA-2026-02-28'),
  ('ZZRG', 'ZZRA', 2026, 2, 'CTA', 'CTA recycled on disposal', 'disposal', 50, '2026-02-28', 'DSP-ZZRG-ZZRA-2026-02-28', 103, 'cta', 'BD-ZZRG-ZZRA-2026-02-28'),
  ('ZZRG', 'ZZRA', 2026, 2, 'ZZ1000', 'Disposal proceeds', 'disposal', 840, '2026-02-28', 'DSP-ZZRG-ZZRA-2026-02-28', 111, 'proceeds', 'BD-ZZRG-ZZRA-2026-02-28'),
  ('ZZRG', 'ZZRA', 2026, 2, 'ZZ4950', 'ZZ gain or loss on disposal', 'disposal', 110, '2026-02-28', 'DSP-ZZRG-ZZRA-2026-02-28', 199, 'gain_loss', 'BD-ZZRG-ZZRA-2026-02-28');
