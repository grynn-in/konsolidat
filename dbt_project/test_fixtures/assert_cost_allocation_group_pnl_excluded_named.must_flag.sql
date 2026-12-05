-- gate: expect assert_cost_allocation_group_pnl_excluded_named flag 3
-- konsol#269 option E final stage must-flag: three allocated slices the group view leaves out,
-- each named with its reason. Group ZZG declared (root row); actual scenario ZZSC; 2026 P1:
--   ZZE1 (full, complete chain) is in the view and must not be listed;
--   ZZE4 is held at equity by ZZG: listed, 'method equity';
--   ZZE1's budget allocation (scenario ZZBUD, type budget): listed, 'scenario not actual';
--   ZZE5 allocates and is in no group's ownership for the period: listed, 'in no group'.
INSERT INTO epm_gold.scenario_definitions (scenario_id, scenario_name, scenario_type, is_active) VALUES
('ZZSC','ZZ actual','actual',1),
('ZZBUD','ZZ budget','budget',1);
INSERT INTO epm_gold.consolidation_groups (consolidation_group, data_area_id, entity_name, reporting_currency) VALUES
('ZZG','','ZZ Group','USD'),
('ZZG','ZZE1','ZZ E1','USD'),
('ZZG','ZZE4','ZZ E4 associate','USD');
INSERT INTO epm_gold.gold_entity_ownership (consolidation_group, data_area_id, fiscal_year, fiscal_period, period_date, chain_depth, owner_group, has_complete_chain, outside_ownership_window, effective_ownership_pct, direct_ownership_pct, consolidation_method) VALUES
('ZZG','ZZE1',2026,1,'2026-01-31',1,'ZZG',1,0,0.7,0.7,'full'),
('ZZG','ZZE4',2026,1,'2026-01-31',1,'ZZG',1,0,0.3,0.3,'equity');
INSERT INTO epm_gold.gold_cost_allocation_pnl (scenario_id, data_area_id, fiscal_year, fiscal_period, allocation_dimension, member, main_account, currency, booked, allocated, after, runs) VALUES
('ZZSC','ZZE1',2026,1,'dim_cost_center','ZZIT','ZZ6000','EUR',1000,-1000,0,['ZZR1']),
('ZZSC','ZZE1',2026,1,'dim_cost_center','ZZSA','ZZ6000','EUR',0,1000,1000,['ZZR1']),
('ZZSC','ZZE4',2026,1,'dim_cost_center','ZZIT','ZZ6000','EUR',200,-200,0,['ZZR5']),
('ZZSC','ZZE4',2026,1,'dim_cost_center','ZZSA','ZZ6000','EUR',0,200,200,['ZZR5']),
('ZZBUD','ZZE1',2026,1,'dim_cost_center','ZZIT','ZZ6000','EUR',900,-900,0,['ZZR6']),
('ZZBUD','ZZE1',2026,1,'dim_cost_center','ZZSA','ZZ6000','EUR',0,900,900,['ZZR6']),
('ZZSC','ZZE5',2026,1,'dim_cost_center','ZZIT','ZZ6000','CHF',300,-300,0,['ZZR7']),
('ZZSC','ZZE5',2026,1,'dim_cost_center','ZZSA','ZZ6000','CHF',0,300,300,['ZZR7']);
