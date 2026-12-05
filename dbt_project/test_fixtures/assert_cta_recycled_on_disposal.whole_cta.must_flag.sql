-- gate: expect assert_cta_recycled_on_disposal flag 1
-- Must-flag fixture: the journal recycled the whole CTA, +50, as the disposal journal did before konsolidat#310 K1.2: the NCI's 15 goes
-- to the group. The line exists, so the old test (does a cta line exist) passed it; the group share is +35, so this flags one row.
-- konsolidat#310 Q3 B (decided 22 Nov 2026 by Deepak Pai), task K1.4, fixture B's CTA figures: ZZRB (EUR, held 70%) is sold in
-- full on 2026-02-28 (FY2026 P2). gold_fx_revaluation carries CTA -50 at P2 (100% of the entity); the NCI's 30% of it is
-- the attribution journal's CTA leg, +15 on 'CTA' (account_role cta). The group carries -50 + 15 = -35, so the disposal
-- journal's cta line (103) recycles +35 (IAS 21.48B). The old expectation was the whole CTA, +50.
-- Model tables seeded (test mode, nothing is built): gold_fx_revaluation, gold_nci_attribution_journal, gold_business_disposal_journal.
-- The live tables may predate the deal table and the attribution journal: bring them to shape.
CREATE TABLE IF NOT EXISTS epm_staging.business_disposals (name String, consolidation_group String, disposed_entity String, disposal_date Date, share_disposed_pct Float64, retained_interest_pct Float64, proceeds_currency String, total_proceeds Float64, ownership_period String) ENGINE = MergeTree ORDER BY name;
CREATE TABLE IF NOT EXISTS epm_gold.gold_nci_attribution_journal (consolidation_group String, data_area_id String, fiscal_year UInt16, fiscal_period UInt16, main_account String, account_name String, reporting_currency String, amount Float64, adjustment_type String, journal_id String, account_role String) ENGINE = MergeTree ORDER BY tuple();
INSERT INTO epm_staging.fiscal_periods
  (fiscal_year, fiscal_period, period_code, period_label, period_type, start_date, end_date, quarter, status)
VALUES
  (2026, 1, 'FY2026-P01', 'Jan 2026', 'Regular', '2026-01-01', '2026-01-31', 'Q1', 'Open'),
  (2026, 2, 'FY2026-P02', 'Feb 2026', 'Regular', '2026-02-01', '2026-02-28', 'Q1', 'Open'),
  (2026, 3, 'FY2026-P03', 'Mar 2026', 'Regular', '2026-03-01', '2026-03-31', 'Q1', 'Open');
INSERT INTO epm_staging.business_disposals
  (name, consolidation_group, disposed_entity, disposal_date, share_disposed_pct, retained_interest_pct, proceeds_currency, total_proceeds, ownership_period)
VALUES
  ('BD-ZZRG-ZZRB-2026-02-28', 'ZZRG', 'ZZRB', '2026-02-28', 70, 0, 'USD', 840, 'ZZ-OP-ZZRB-1');
INSERT INTO epm_gold.gold_fx_revaluation
  (consolidation_group, data_area_id, fiscal_year, fiscal_period, reporting_currency, accounting_currency,
   adjustment_type, main_account, closing_rate, average_rate, cta_amount)
VALUES
  ('ZZRG', 'ZZRB', 2026, 1, 'USD', 'EUR', 'CTA', 'CTA', 1.20, 1.20, 0),
  ('ZZRG', 'ZZRB', 2026, 2, 'USD', 'EUR', 'CTA', 'CTA', 1.25, 1.00, -50);
INSERT INTO epm_gold.gold_nci_attribution_journal
  (consolidation_group, data_area_id, fiscal_year, fiscal_period, main_account, account_name, reporting_currency, amount, adjustment_type, journal_id, account_role)
VALUES
  ('ZZRG', 'ZZRB', 2026, 2, 'CTA', 'CTA', 'USD', 15, 'nci_attribution', 'NCI-ZZRG-ZZRB-2026-P2', 'cta');
INSERT INTO epm_gold.gold_business_disposal_journal
  (consolidation_group, data_area_id, fiscal_year, fiscal_period, main_account, account_name, adjustment_type, adjustment_amount, disposal_date, journal_id, line_no, account_role, deal)
VALUES
  ('ZZRG', 'ZZRB', 2026, 2, 'CTA', 'CTA', 'disposal', 50, '2026-02-28', 'DSP-ZZRG-ZZRB-2026-02-28', 103, 'cta', 'BD-ZZRG-ZZRB-2026-02-28');
