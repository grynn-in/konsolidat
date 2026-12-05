-- gate: build +assert_equity_rate_not_orphaned
-- gate: expect assert_equity_rate_not_orphaned flag 1
-- Must-flag fixture for assert_equity_rate_not_orphaned (konsolidat#294, from #120(b)).
--
-- The ZZ group has one entity node, ZZOP, and one Historical Equity Rate for a pair
-- (ZZGRP, ZZGHOST) that is no node. The test must flag exactly:
--     ZZGRP  ZZGHOST  orphan_equity_rate
-- Re-key the rate to ZZOP and the same rows must PASS.

INSERT INTO epm_staging.main_accounts (main_account, account_name, chart_of_accounts, parent_account, is_group, account_type, statement_section, sub_section, normal_balance, time_balance, fx_method, is_posting, is_suspended, allow_ic, cf_category, cf_line_item, is_cash, main_account_category, status, is_retained_earnings) VALUES
('ZZ', 'ZZ group chart', 'ZZCOA', '', 1, '', '', '', '', '', '', 0, 0, 0, '', '', 0, '', 'Published', 0),
('ZZ1000', 'ZZ cash', 'ZZCOA', 'ZZ', 0, 'Asset', 'Balance Sheet', 'Current Assets', 'Debit', 'Balance', 'closing', 1, 0, 0, '', '', 1, 'CASH', 'Published', 0),
('ZZ3000', 'ZZ share capital', 'ZZCOA', 'ZZ', 0, 'Equity', 'Balance Sheet', 'Equity', 'Credit', 'Balance', 'historical', 1, 0, 0, '', '', 0, 'EQUITY', 'Published', 0),
('ZZ3100', 'ZZ retained earnings', 'ZZCOA', 'ZZ', 0, 'Equity', 'Balance Sheet', 'Equity', 'Credit', 'Balance', 'closing', 1, 0, 0, '', '', 0, 'EQUITY', 'Published', 1),
('ZZ4000', 'ZZ revenue', 'ZZCOA', 'ZZ', 0, 'Revenue', 'Profit and Loss', 'Revenue', 'Credit', 'Period', 'average', 1, 0, 0, '', '', 0, 'REVENUE', 'Published', 0);

INSERT INTO epm_staging.cash_flow_categories VALUES
('ZZ1000', 'Operating', 'Cash', 1, 'Published'),
('ZZ3000', 'Financing', 'Share capital', 0, 'Published'),
('ZZ3100', 'Financing', 'Retained earnings', 0, 'Published');

INSERT INTO epm_staging.entities VALUES ('ZZOP', 'ZZ Operating', 'ZZGRP', 0, 'Active', 'USD', 'DE', '');

INSERT INTO epm_staging.fiscal_periods (fiscal_year, fiscal_period, period_code, period_label, period_type, start_date, end_date, quarter, status) VALUES
(2026, 1, 'FY2026-P01', 'Jan 2026', 'Regular', '2026-01-01', '2026-01-31', 'Q1', 'Open'),
(2026, 13, 'FY2026-P13', 'FY2026 closing', 'Closing', '2026-12-31', '2026-12-31', 'Q4', 'Open');

-- The group reports in USD, so an EUR entity must be translated.
INSERT INTO epm_gold.consolidation_groups (consolidation_group, data_area_id, entity_name, reporting_currency) VALUES
('ZZGRP', '', 'ZZ Group', 'USD'),
('ZZGRP', 'ZZOP', 'ZZ Operating', 'USD');

INSERT INTO epm_staging.consolidation_hierarchy (consolidation_group, data_area_id, parent_group, hierarchy_level, path) VALUES
('ZZGRP', 'ZZOP', '', 1, 'ZZGRP');

INSERT INTO epm_staging.consolidation_ancestry
  (consolidation_group, data_area_id, link_group, link_data_area_id, link_depth, depth, path, path_id, link_owner_group, link_owner_data_area_id)
VALUES ('ZZGRP', 'ZZOP', 'ZZGRP', 'ZZOP', 1, 1, 'ZZGRP/ZZOP', 'ZZGRP/ZZOP', 'ZZGRP', '');

INSERT INTO epm_staging.ownership_periods (consolidation_group, data_area_id, effective_date, ownership_pct, consolidation_method) VALUES
('ZZGRP', 'ZZOP', '2020-01-01', 100, 'full');

INSERT INTO epm_gold.currencies VALUES ('USD', 'US Dollar', '$', 2, 0);

INSERT INTO epm_gold.scenario_definitions (scenario_id, scenario_name, scenario_type, is_active) VALUES
('ACTUAL', 'Actual', 'actual', 1), ('BUDGET', 'Budget', 'budget', 1), ('FORECAST', 'Forecast', 'forecast', 1);

-- ZZ3000 carries a non-zero balance: equity that has to be translated somehow.
INSERT INTO epm_raw.trial_balance_submissions (batch_id, data_area_id, fiscal_year, fiscal_period, main_account, debit_amount, credit_amount, description, submission_name, submitted_at) VALUES
('ZZB1', 'ZZOP', 2026, 1, 'ZZ1000', 150, 0, '', 'ZZ-TBS-1', now()),
('ZZB1', 'ZZOP', 2026, 1, 'ZZ3000', 0, 50, '', 'ZZ-TBS-1', now()),
('ZZB1', 'ZZOP', 2026, 1, 'ZZ4000', 0, 100, '', 'ZZ-TBS-1', now());

INSERT INTO epm_raw.trial_balance_submission_control (batch_id, submission_name, data_area_id, fiscal_year, fiscal_period, row_count, claimed_at, amount_basis) VALUES
('ZZB1', 'ZZ-TBS-1', 'ZZOP', 2026, 1, 3, now(), 'Period movement');

-- The orphan: a rate keyed to a (group, entity) pair that is no node.
INSERT INTO epm_staging.historical_equity_rates
  (consolidation_group, data_area_id, main_account, rate_date, historical_rate, to_currency, rate_set)
VALUES
  ('ZZGRP', 'ZZGHOST', 'ZZ3000', '2026-01-01', 1.100000, 'USD', 'ZZACT');
-- konsol#348 S4-Q7 (a): the one Rate Set flagged Is Actuals. The test reads tranches of this set
-- only, and `+assert_equity_rate_not_orphaned` selects assert_exactly_one_actuals_rate_set (error), which
-- needs exactly one flagged set.
INSERT INTO epm_staging.rate_sets
  (rate_set, label, is_actuals)
VALUES
  ('ZZACT', 'ZZ actuals', 1);
