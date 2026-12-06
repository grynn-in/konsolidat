-- gate: expect assert_partial_period_treatment_declared flag 1
-- gate: build gold_ownership_exits assert_partial_period_treatment_declared
-- konsolidat#652 re-review, finding 1 (partial-period treatment is declared, never defaulted: Deepak Pai, 18 Sep 2026).
-- The graph (konsol#117): group ZZT holds the sub-group ZZTA 100% (full), and ZZTA holds ZZTD 100% (full), one path.
-- ZZTA sells ZZTD outside the group: ZZTD's link ends 2026-03-10 and nothing picks it up. ZZTA's own link to ZZT ends
-- 2026-04-14 and a successor Ownership Period starts 2026-04-15, so ZZTA stays in the group. ZZTD is consolidated
-- through March (a link that ends inside a period holds it for that period) and not in April: F = FY2026 P4.
-- The end that caused the exit is 10 Mar, inside P3. 14 Apr is inside F and a successor continues it, so it caused
-- nothing; an end inside a Regular F never causes the exit at F. P = P3 (IFRS 10.25), cut on 10 Mar.
-- The root ZZT declares no partial_period_treatment (''). Exactly one row: ZZT / ZZTD / 2026-03-10.
-- RED before the fix: P was P4 (on the continued end 14 Apr), so the cut 10 Mar fell outside P's span and nothing
-- flagged.
ALTER TABLE epm_staging.consolidation_ancestry ADD COLUMN IF NOT EXISTS path_id String, ADD COLUMN IF NOT EXISTS link_owner_group String, ADD COLUMN IF NOT EXISTS link_owner_data_area_id String;
ALTER TABLE epm_staging.ownership_periods ADD COLUMN IF NOT EXISTS owner_group String, ADD COLUMN IF NOT EXISTS owner_data_area_id String, MODIFY ORDER BY (consolidation_group, data_area_id, effective_date, owner_group, owner_data_area_id);
CREATE TABLE IF NOT EXISTS epm_staging.consolidation_method_declarations (consolidation_group String, data_area_id String, consolidation_method String, effective_date Date, end_date Date DEFAULT '9999-12-31', reason String, updated_at DateTime DEFAULT now()) ENGINE = ReplacingMergeTree(updated_at) ORDER BY (consolidation_group, data_area_id, effective_date);
CREATE TABLE IF NOT EXISTS epm_staging.business_combinations (name String, consolidation_group String, acquired_entity String, acquisition_date Date, share_acquired_pct Float64, consideration_currency String, total_consideration Float64, net_assets_acquired Float64, fair_value_adjustments Float64, goodwill Float64, bargain_purchase_gain Float64, nci_at_acquisition Float64, ownership_period String) ENGINE = MergeTree ORDER BY name;
ALTER TABLE epm_staging.business_combinations ADD COLUMN IF NOT EXISTS nci_measurement String DEFAULT '';
ALTER TABLE epm_staging.business_combinations ADD COLUMN IF NOT EXISTS nci_fair_value Float64 DEFAULT 0;
CREATE TABLE IF NOT EXISTS epm_staging.business_combination_consideration (parent String, idx UInt16, component String, amount Float64, currency String, settlement_date Date, description String) ENGINE = MergeTree ORDER BY (parent, idx);
CREATE TABLE IF NOT EXISTS epm_staging.business_combination_acquired_balances (parent String, idx UInt16, main_account String, book_amount Float64, fair_value_adjustment Float64, note String) ENGINE = MergeTree ORDER BY (parent, idx);
CREATE TABLE IF NOT EXISTS epm_staging.business_combination_costs (parent String, idx UInt16, kind String, amount Float64, currency String, description String) ENGINE = MergeTree ORDER BY (parent, idx);
CREATE TABLE IF NOT EXISTS epm_staging.business_disposals (name String, consolidation_group String, disposed_entity String, disposal_date Date, share_disposed_pct Float64, retained_interest_pct Float64, proceeds_currency String, total_proceeds Float64, ownership_period String) ENGINE = MergeTree ORDER BY name;
CREATE TABLE IF NOT EXISTS epm_staging.business_disposal_proceeds (parent String, idx UInt16, component String, amount Float64, currency String, settlement_date Date, description String) ENGINE = MergeTree ORDER BY (parent, idx);
ALTER TABLE epm_gold.consolidation_groups ADD COLUMN IF NOT EXISTS partial_period_treatment String DEFAULT '';
INSERT INTO epm_staging.consolidation_ancestry
  (consolidation_group, data_area_id, link_group, link_data_area_id, link_depth, depth, path, path_id, link_owner_group, link_owner_data_area_id)
VALUES
  ('ZZT', 'ZZTA', 'ZZTA', 'ZZTA', 1, 1, 'ZZT/ZZTA', 'ZZT/ZZTA', 'ZZT', ''),
  ('ZZT', 'ZZTD', 'ZZTA', 'ZZTA', 1, 2, 'ZZT/ZZTA/ZZTD', 'ZZT/ZZTA/ZZTD', 'ZZT', ''),
  ('ZZT', 'ZZTD', 'ZZTA', 'ZZTD', 2, 2, 'ZZT/ZZTA/ZZTD', 'ZZT/ZZTA/ZZTD', 'ZZTA', 'ZZTA');
INSERT INTO epm_staging.ownership_periods
  (consolidation_group, data_area_id, effective_date, end_date, ownership_pct, consolidation_method, owner_group, owner_data_area_id, is_disposal, disposal_date)
VALUES
  ('ZZTA', 'ZZTA', '2020-01-01', '2026-04-14', 100, 'full', 'ZZT', '', 0, '9999-12-31'),
  ('ZZTA', 'ZZTA', '2026-04-15', '2149-06-06', 100, 'full', 'ZZT', '', 0, '9999-12-31'),
  ('ZZTA', 'ZZTD', '2020-01-01', '2026-03-10', 100, 'full', 'ZZTA', 'ZZTA', 0, '9999-12-31');
INSERT INTO epm_staging.fiscal_periods
  (fiscal_year, fiscal_period, period_code, period_label, period_type, start_date, end_date, quarter, status)
VALUES
  (2026, 1, 'FY2026-P01', 'Jan 2026', 'Regular', '2026-01-01', '2026-01-31', 'Q1', 'Open'),
  (2026, 2, 'FY2026-P02', 'Feb 2026', 'Regular', '2026-02-01', '2026-02-28', 'Q1', 'Open'),
  (2026, 3, 'FY2026-P03', 'Mar 2026', 'Regular', '2026-03-01', '2026-03-31', 'Q1', 'Open'),
  (2026, 4, 'FY2026-P04', 'Apr 2026', 'Regular', '2026-04-01', '2026-04-30', 'Q2', 'Open'),
  (2026, 5, 'FY2026-P05', 'May 2026', 'Regular', '2026-05-01', '2026-05-31', 'Q2', 'Open');
INSERT INTO epm_gold.consolidation_groups
  (consolidation_group, data_area_id, entity_name, reporting_currency, partial_period_treatment)
VALUES
  ('ZZT', '', 'ZZ Exit Group', 'USD', '');

