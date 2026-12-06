-- gate: expect assert_retained_associate_share_after_disposal flag 1 business_disposal=BD-ZZG-ZZA-2026-02-10
-- konsolidat#310 K2.3 (standing rule, NOT Deepak Pai's own pick): a disposal that keeps 30% as an associate
-- (method 'equity') on 2026-02-10, inside FY2026 P2 (ends 2026-02-28): the equity-method share of ZZA's result for
-- the 18 days after the disposal is not recognised in P2. Flagged 1.
-- Not flagged: BD ZZB keeps 30% at 'equity' on 2026-03-31 (P3's last day); BD ZZC keeps 20% at 'none' on 2026-02-10
-- (an IFRS 9 asset); BD ZZD keeps nothing on 2026-02-10. The Opening P0 on 2026-01-01 never holds a deal.
ALTER TABLE epm_gold.consolidation_groups ADD COLUMN IF NOT EXISTS partial_period_treatment String DEFAULT '';
CREATE TABLE IF NOT EXISTS epm_staging.business_disposals (name String, consolidation_group String, disposed_entity String, disposal_date Date, share_disposed_pct Float64, retained_interest_pct Float64, proceeds_currency String, total_proceeds Float64, ownership_period String, retained_interest_fair_value Float64 DEFAULT 0, retained_interest_currency String DEFAULT '', retained_interest_method String DEFAULT '', retained_ownership_period String DEFAULT '') ENGINE = MergeTree ORDER BY name;
INSERT INTO epm_staging.fiscal_periods
  (fiscal_year, fiscal_period, period_code, period_label, period_type, start_date, end_date, quarter, status)
VALUES
  (2026, 0, 'FY2026-P00', 'Opening 2026', 'Opening', '2026-01-01', '2026-01-01', 'Q1', 'Open'),
  (2026, 1, 'FY2026-P01', 'Jan 2026', 'Regular', '2026-01-01', '2026-01-31', 'Q1', 'Open'),
  (2026, 2, 'FY2026-P02', 'Feb 2026', 'Regular', '2026-02-01', '2026-02-28', 'Q1', 'Open'),
  (2026, 3, 'FY2026-P03', 'Mar 2026', 'Regular', '2026-03-01', '2026-03-31', 'Q1', 'Open');
INSERT INTO epm_gold.consolidation_groups
  (consolidation_group, data_area_id, entity_name, reporting_currency, partial_period_treatment)
VALUES
  ('ZZG', '', 'ZZ Group', 'USD', 'Whole period');
INSERT INTO epm_staging.business_disposals
  (name, consolidation_group, disposed_entity, disposal_date, share_disposed_pct, retained_interest_pct, proceeds_currency, total_proceeds, ownership_period, retained_interest_method, retained_interest_fair_value, retained_interest_currency, retained_ownership_period)
VALUES
  ('BD-ZZG-ZZA-2026-02-10', 'ZZG', 'ZZA', '2026-02-10', 70, 30, 'USD', 700, 'ZZ-OP-ZZA-1', 'equity', 300, 'USD', 'ZZ-OP-ZZA-2'),
  ('BD-ZZG-ZZB-2026-03-31', 'ZZG', 'ZZB', '2026-03-31', 70, 30, 'USD', 700, 'ZZ-OP-ZZB-1', 'equity', 300, 'USD', 'ZZ-OP-ZZB-2'),
  ('BD-ZZG-ZZC-2026-02-10', 'ZZG', 'ZZC', '2026-02-10', 80, 20, 'USD', 800, 'ZZ-OP-ZZC-1', 'none', 200, 'USD', 'ZZ-OP-ZZC-2'),
  ('BD-ZZG-ZZD-2026-02-10', 'ZZG', 'ZZD', '2026-02-10', 100, 0, 'USD', 1000, 'ZZ-OP-ZZD-1', '', 0, '', '');
