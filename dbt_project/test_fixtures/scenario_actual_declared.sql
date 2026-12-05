-- gate: build +gold_variance_analysis +gold_variance_quarterly +gold_variance_ytd assert_scenario_rows_declared assert_variance_covers_budget_scenarios
-- gate: expect assert_scenario_rows_declared pass
-- gate: expect assert_variance_covers_budget_scenarios pass
-- konsolidat#206 (PR #211 review 2): the GL branch of gold_scenario_trial_balance is stamped with the site's
-- declared actual scenario, not the literal 'ACTUAL'.
-- `+gold_variance_analysis +gold_variance_quarterly +gold_variance_ytd assert_scenario_rows_declared
-- assert_variance_covers_budget_scenarios` must BUILD and PASS on these rows.
--
-- Entity ZZE1 (USD), trial balance (period movement), FY2026 P1: ZZ1000 cash Dr 1000 | ZZ4000 revenue Cr 1000.
-- Declared scenarios: ZZ_ACT (actual, active) and ZZ_B26 (budget, active). No 'ACTUAL' row is declared.
-- Budget Entry lines (epm_raw.budget_entries, debit/credit, Period movement), base layer: ZZ_B26 FY2026 P1 ZZ4000 -1200.
-- The GL rows must carry scenario_id ZZ_ACT, so assert_scenario_rows_declared passes and the variance models
-- (which keep only active actual-type scenarios) carry the actuals under ZZ_B26, which
-- assert_variance_covers_budget_scenarios checks amount by amount. Under the literal 'ACTUAL' the GL rows are
-- undeclared: assert_scenario_rows_declared fails ('ACTUAL', 'gl', 'undeclared').
--
-- The lineage of gold_scenario_trial_balance reads these tables too, empty here, so they are named to exist
-- (empty): epm_raw.fiscal_calendar_years,
-- epm_raw.general_journal_account_entry_bi_entities, epm_raw.general_journal_entry_bi_entities,
-- epm_gold.budget_annual_input, epm_gold.spread_profiles,
-- epm_staging.dimension_mappings.
--
-- The live submission tables and chart may predate their partner, basis and retained-earnings columns: add them first.
-- konsol#348 S3 B4: gold_spread_budget reads budget_annual_input.cycle (B3w); the live table may predate it:
-- add it to the scratch clone first.
ALTER TABLE epm_gold.budget_annual_input ADD COLUMN IF NOT EXISTS cycle String;
ALTER TABLE epm_raw.trial_balance_submissions ADD COLUMN IF NOT EXISTS partner_data_area_id String DEFAULT '';
ALTER TABLE epm_raw.trial_balance_submission_control ADD COLUMN IF NOT EXISTS amount_basis String DEFAULT '';
ALTER TABLE epm_staging.main_accounts ADD COLUMN IF NOT EXISTS is_retained_earnings UInt8 DEFAULT 0;
-- konsol#287: the budget input tables name no dimension; konsol adds the site's
-- declared ones. These rows carry dim_cost_center and dim_department, so the
-- columns are added first, for a stack whose site declares neither.
-- konsol#348 S3 B6: gold_scenario_trial_balance now carries the entity's accounting currency from
-- silver_entity_currencies (epm_staging.entities), and the build runs assert_every_tb_entity_has_a_currency
-- and assert_budget_currency_is_entity_currency on the way, so the entity declares its currency, as on a site.
INSERT INTO epm_staging.entities
  (data_area_id, entity_name, parent_entity, is_group, status, accounting_currency, country, erp_source)
VALUES
  ('ZZE1', 'ZZ entity 1', '', 0, 'Published', 'USD', 'US', '');
INSERT INTO epm_staging.main_accounts
  (main_account, account_name, chart_of_accounts, parent_account, is_group, account_type, statement_section, sub_section, normal_balance, time_balance, fx_method, is_posting, is_suspended, allow_ic, cf_category, cf_line_item, is_cash, main_account_category, status, is_retained_earnings)
VALUES
  ('ZZ1000', 'ZZ cash', 'ZZCOA', '', 0, 'Asset', 'Balance Sheet', 'Current Assets', 'Debit', 'Balance', 'closing', 1, 0, 0, '', '', 1, 'CASH', 'Published', 0),
  ('ZZ4000', 'ZZ revenue', 'ZZCOA', '', 0, 'Revenue', 'Profit and Loss', 'Revenue', 'Credit', 'Period', 'average', 1, 0, 0, '', '', 0, 'REVENUE', 'Published', 0);
INSERT INTO epm_staging.fiscal_periods
  (fiscal_year, fiscal_period, period_code, period_label, period_type, start_date, end_date, quarter, status)
VALUES
  (2026, 1, 'FY2026-P01', 'Jan 2026', 'Regular', '2026-01-01', '2026-01-31', 'Q1', 'Open'),
  (2026, 13, 'FY2026-P13', 'FY2026 closing', 'Closing', '2026-12-31', '2026-12-31', 'Q4', 'Open');
INSERT INTO epm_raw.trial_balance_submissions
  (batch_id, data_area_id, fiscal_year, fiscal_period, main_account, debit_amount, credit_amount, description, submission_name, submitted_at, partner_data_area_id)
VALUES
  ('ZZB1', 'ZZE1', 2026, 1, 'ZZ1000', 1000, 0, '', 'ZZ-TBS-1', '2026-02-05 09:00:00', ''),
  ('ZZB1', 'ZZE1', 2026, 1, 'ZZ4000', 0, 1000, '', 'ZZ-TBS-1', '2026-02-05 09:00:00', '');
INSERT INTO epm_raw.trial_balance_submission_control
  (batch_id, submission_name, data_area_id, fiscal_year, fiscal_period, row_count, claimed_at, amount_basis)
VALUES
  ('ZZB1', 'ZZ-TBS-1', 'ZZE1', 2026, 1, 2, '2026-02-05 09:00:00', 'Period movement');
INSERT INTO epm_gold.scenario_definitions
  (scenario_id, scenario_name, scenario_type, is_active)
VALUES
  ('ZZ_ACT', 'ZZ actual', 'actual', 1),
  ('ZZ_B26', 'ZZ budget 2026', 'budget', 1);
INSERT INTO epm_raw.budget_entries
  (entry_name, cycle, scenario_id, layer, data_area_id, fiscal_year, fiscal_period, main_account, debit, credit, currency, amount_basis, dim_cost_center, dim_department)
VALUES
  ('ZZ-BE-1', 'ZZ-CY-2026', 'ZZ_B26', 'base', 'ZZE1', 2026, 1, 'ZZ4000', 0, 1200, 'USD', 'Period movement', '', '');
-- konsol#220 row H9b: these lines name epm_staging.reporting_hierarchies so the gate clones it empty, as on a
-- fresh site with no hierarchy (the dated hierarchy tests must then have nothing to check). No hierarchy rows.
-- The live table may predate the two tranche columns: add them first.
ALTER TABLE epm_staging.reporting_hierarchies ADD COLUMN IF NOT EXISTS member_effective_from Date32 DEFAULT '1900-01-01';
ALTER TABLE epm_staging.reporting_hierarchies ADD COLUMN IF NOT EXISTS member_effective_to Date32 DEFAULT '2299-12-31';
-- A table that already has them as plain Date (1970-01-01..2149-06-06 clamps both ends) becomes Date32.
ALTER TABLE epm_staging.reporting_hierarchies MODIFY COLUMN member_effective_from Date32 DEFAULT '1900-01-01';
ALTER TABLE epm_staging.reporting_hierarchies MODIFY COLUMN member_effective_to Date32 DEFAULT '2299-12-31';
-- konsolidat#209 option B: the materiality floor is half a minor unit of the group's reporting currency (or
-- the amount's own), read from epm_gold.currencies; a currency with no row refuses the build.
INSERT INTO epm_gold.currencies
  (currency_code, currency_name, symbol, minor_unit)
VALUES
  ('USD', 'US Dollar', '$', 2);
