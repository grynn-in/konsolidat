-- gate: expect assert_disposal_gain_loss_exists flag 1 cause=no_retained_interest_line
-- konsolidat#310 K2.3 review round 2, finding 4: the second branch judges the stake's fair value in the GROUP currency,
-- at the disposal period's Closing rate, as gold_business_disposal_journal does before it posts line 106 (fair value x
-- rate above materiality_floor()). ZZRG (USD) keeps 30% of ZZRA valued at 0.004 ZZX; Closing ZZX->USD for FY2026 P2 is
-- 10, so the stake is 0.04 USD, above the floor of 0.005, and line 106 is due. The seeded journal has none: one row.
-- Red on b649b67: it compared 0.004 in ZZX with the floor and named nothing.
CREATE TABLE IF NOT EXISTS epm_staging.business_disposals (name String, consolidation_group String, disposed_entity String, disposal_date Date, share_disposed_pct Float64, retained_interest_pct Float64, proceeds_currency String, total_proceeds Float64, ownership_period String, retained_interest_fair_value Float64 DEFAULT 0, retained_interest_currency String DEFAULT '', retained_interest_method String DEFAULT '', retained_ownership_period String DEFAULT '') ENGINE = MergeTree ORDER BY name;
INSERT INTO epm_gold.consolidation_groups
  (consolidation_group, data_area_id, entity_name, reporting_currency)
VALUES
  ('ZZRG', '', 'ZZ Retained Group', 'USD'),
  ('ZZRG', 'ZZRA', 'ZZ Retained A', 'USD');
INSERT INTO epm_staging.business_disposals
  (name, consolidation_group, disposed_entity, disposal_date, share_disposed_pct, retained_interest_pct, proceeds_currency, total_proceeds, ownership_period, retained_interest_method, retained_interest_fair_value, retained_interest_currency, retained_ownership_period)
VALUES
  ('BD-ZZRG-ZZRA-2026-02-28', 'ZZRG', 'ZZRA', '2026-02-28', 70, 30, 'USD', 840, 'ZZ-OP-ZZRA', 'equity', 0.004, 'ZZX', 'ZZ-OP-ZZRA-2');
INSERT INTO epm_staging.rate_sets
  (rate_set, label, is_actuals)
VALUES
  ('ZZACT', 'ZZ actuals', 1);
INSERT INTO epm_staging.group_exchange_rates
  (to_currency, from_currency, fiscal_year, fiscal_period, rate_type, rate, document, rate_set)
VALUES
  ('USD', 'ZZX', 2026, 2, 'Closing', 10, 'ZZ-GER-2026-02', 'ZZACT'),
  ('USD', 'ZZX', 2026, 2, 'Average', 10, 'ZZ-GER-2026-02', 'ZZACT');
INSERT INTO epm_gold.gold_business_disposal_journal
  (consolidation_group, data_area_id, fiscal_year, fiscal_period, main_account, account_name, adjustment_type, adjustment_amount, disposal_date, journal_id, line_no, account_role, deal)
VALUES
  ('ZZRG', 'ZZRA', 2026, 2, 'ZZ1100', 'ZZ receivables', 'disposal', -1250, '2026-02-28', 'DSP-ZZRG-ZZRA-2026-02-28', 0, 'carried', 'BD-ZZRG-ZZRA-2026-02-28'),
  ('ZZRG', 'ZZRA', 2026, 2, 'ZZ2100', 'ZZ payables', 'disposal', 250, '2026-02-28', 'DSP-ZZRG-ZZRA-2026-02-28', 0, 'carried', 'BD-ZZRG-ZZRA-2026-02-28'),
  ('ZZRG', 'ZZRA', 2026, 2, 'CTA', 'CTA recycled on disposal', 'disposal', 50, '2026-02-28', 'DSP-ZZRG-ZZRA-2026-02-28', 103, 'cta', 'BD-ZZRG-ZZRA-2026-02-28'),
  ('ZZRG', 'ZZRA', 2026, 2, 'ZZ1000', 'Disposal proceeds', 'disposal', 840, '2026-02-28', 'DSP-ZZRG-ZZRA-2026-02-28', 111, 'proceeds', 'BD-ZZRG-ZZRA-2026-02-28'),
  ('ZZRG', 'ZZRA', 2026, 2, 'ZZ4950', 'ZZ gain or loss on disposal', 'disposal', 110, '2026-02-28', 'DSP-ZZRG-ZZRA-2026-02-28', 199, 'gain_loss', 'BD-ZZRG-ZZRA-2026-02-28');
