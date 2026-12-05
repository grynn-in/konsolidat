-- Passing fixture for assert_equity_rate_matches_a_node (konsolidat#294, option A,
-- decided by Deepak Pai, 27 Nov 2026).
--
-- Every Historical Equity Rate names a (group, entity) pair that is an entity node of
-- the group, so nothing is named. The must_flag twin adds one rate under a pair that
-- is no node.
--
-- Nodes:  ZZGRP / ZZOP
-- Rates:  ZZGRP / ZZOP / ZZ3000, two tranches -> a node, must PASS

INSERT INTO epm_gold.consolidation_groups (consolidation_group, data_area_id, entity_name, reporting_currency) VALUES
('ZZGRP', '', 'ZZ Group', 'USD'),
('ZZGRP', 'ZZOP', 'ZZ Operating', 'USD');

-- konsol#348 S4-Q7 (a): the one Rate Set flagged Is Actuals (tests/test_rate_sets_ddl.py requires
-- every fixture that seeds a rate to seed exactly one). The node check reads every set.
INSERT INTO epm_staging.rate_sets (rate_set, label, is_actuals) VALUES ('ZZACT', 'ZZ actuals', 1);

-- The live rate table may predate konsol#374's to_currency and konsol#348's rate_set:
-- add them to the scratch clone first.
ALTER TABLE epm_staging.historical_equity_rates ADD COLUMN IF NOT EXISTS to_currency LowCardinality(String);
ALTER TABLE epm_staging.historical_equity_rates ADD COLUMN IF NOT EXISTS rate_set String;
INSERT INTO epm_staging.historical_equity_rates
  (consolidation_group, data_area_id, main_account, rate_date, historical_rate, to_currency, rate_set)
VALUES
  ('ZZGRP', 'ZZOP', 'ZZ3000', '2026-01-01', 1.25, 'USD', 'ZZACT'),
  ('ZZGRP', 'ZZOP', 'ZZ3000', '2026-07-01', 1.30, 'USD', 'ZZACT');
