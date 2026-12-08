-- gate: build gold_budget_ownership_exits assert_budget_exit_treatment_declared
-- gate: expect assert_budget_exit_treatment_declared pass
-- epm_gold.gold_budget_equity_method is named so the gate creates it, empty: no associate pick-up (konsol#660 B2).
-- konsolidat#652 review, finding 5: rule 3 calls an exit mid-period on the span the journals cut on: the end that
-- caused it falls on or after the exit period's start and before its end. A calendar that does not declare February:
-- ZZK1 (full 100%) leaves when its only link ends on 2026-02-10. It is consolidated in P1 (Jan, the link ends after
-- 31 Jan) and not in P3 (Mar), the first period out. No declared Regular period holds 10 Feb, so the exit period is P3
-- itself, and 10 Feb is before P3's start: the journals cut nothing (exit_prorations: cut >= span start), so the exit is
-- not mid-period, and the blank partial_period_treatment on the root ZZK is not flagged.
-- RED before the fix: rule 3 read 'end_date != the period end' with no lower bound, so 10 Feb != 31 Mar flagged ZZK.
ALTER TABLE epm_staging.consolidation_ancestry ADD COLUMN IF NOT EXISTS path_id String, ADD COLUMN IF NOT EXISTS link_owner_group String, ADD COLUMN IF NOT EXISTS link_owner_data_area_id String;
ALTER TABLE epm_staging.ownership_periods ADD COLUMN IF NOT EXISTS owner_group String, ADD COLUMN IF NOT EXISTS owner_data_area_id String, MODIFY ORDER BY (consolidation_group, data_area_id, effective_date, owner_group, owner_data_area_id);
CREATE TABLE IF NOT EXISTS epm_staging.consolidation_method_declarations (consolidation_group String, data_area_id String, consolidation_method String, effective_date Date, end_date Date DEFAULT '9999-12-31', reason String, updated_at DateTime DEFAULT now()) ENGINE = ReplacingMergeTree(updated_at) ORDER BY (consolidation_group, data_area_id, effective_date);
CREATE TABLE IF NOT EXISTS epm_staging.business_disposals (name String, consolidation_group String, disposed_entity String, disposal_date Date, share_disposed_pct Float64, retained_interest_pct Float64, proceeds_currency String, total_proceeds Float64, ownership_period String) ENGINE = MergeTree ORDER BY name;
ALTER TABLE epm_gold.consolidation_groups ADD COLUMN IF NOT EXISTS partial_period_treatment String DEFAULT '', ADD COLUMN IF NOT EXISTS exit_gain_loss_account String DEFAULT '', ADD COLUMN IF NOT EXISTS disposal_gain_loss_account String DEFAULT '', ADD COLUMN IF NOT EXISTS budget_exit_treatment String DEFAULT '';
INSERT INTO epm_staging.fiscal_periods
  (fiscal_year, fiscal_period, period_code, period_label, period_type, start_date, end_date, quarter, status)
VALUES
  (2026, 1, 'FY2026-P01', 'Jan 2026', 'Regular', '2026-01-01', '2026-01-31', 'Q1', 'Open'),
  (2026, 3, 'FY2026-P03', 'Mar 2026', 'Regular', '2026-03-01', '2026-03-31', 'Q1', 'Open'),
  (2026, 4, 'FY2026-P04', 'Apr 2026', 'Regular', '2026-04-01', '2026-04-30', 'Q2', 'Open');
INSERT INTO epm_staging.budget_cycles
  (name, scenario_id, fiscal_year, rate_set, as_of_date, horizon_periods)
VALUES
  ('ZZ-CY-2026', 'ZZ_PLAN_2026', 2026, 'ZZBUD', '2026-01-01', 12);
INSERT INTO epm_gold.consolidation_groups
  (consolidation_group, data_area_id, entity_name, reporting_currency, partial_period_treatment, exit_gain_loss_account, disposal_gain_loss_account, budget_exit_treatment)
VALUES
  ('ZZK', '', 'ZZ ZZK', 'USD', '', 'ZZ9100', '', 'Follow ownership');
INSERT INTO epm_staging.consolidation_ancestry
  (consolidation_group, data_area_id, link_group, link_data_area_id, link_depth, depth, path, path_id, link_owner_group, link_owner_data_area_id)
VALUES
  ('ZZK', 'ZZK1', 'ZZK', 'ZZK1', 1, 1, 'ZZK/ZZK1', 'ZZK/ZZK1', 'ZZK', '');
INSERT INTO epm_staging.ownership_periods
  (consolidation_group, data_area_id, effective_date, end_date, ownership_pct, consolidation_method, owner_group, owner_data_area_id, is_disposal, disposal_date)
VALUES
  ('ZZK', 'ZZK1', '2020-01-01', '2026-02-10', 100, 'full', 'ZZK', '', 0, '9999-12-31');
