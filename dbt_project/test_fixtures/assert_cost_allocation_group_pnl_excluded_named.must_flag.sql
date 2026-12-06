-- gate: expect assert_cost_allocation_group_pnl_excluded_named flag 6
-- konsol#269 option E final stage must-flag (konsol#757 review m3: every reason covered): six
-- allocated slices the group view leaves out, each named with its reason. Group ZZG declared (root
-- row); actual scenario ZZSC; 2026 P1:
--   ZZE1 (full, complete chain, inside the window) is in the view and must not be listed;
--   ZZE4 is held at equity by ZZG: listed, 'method equity';
--   ZZE1's budget allocation (scenario ZZBUD, type budget): listed, 'scenario not actual';
--   ZZE5 allocates and is in no group's ownership for the period: listed, 'in no group';
--   ZZE6 has ownership history with ZZG but none covering P1 (outside_ownership_window 1, which the
--     resolution writes with method none and chain 0): listed once, 'outside the ownership window';
--   ZZE7's chain has an unrecorded link (has_complete_chain 0, method full): listed, 'chain unresolved';
--   ZZE8 is declared method none (complete chain, inside the window): listed, 'method none'.
-- One row each: the reasons are tested in that order, so an entity outside the window or with an
-- unresolved chain is named for that, never for the method none the resolution gives it.
INSERT INTO epm_gold.scenario_definitions (scenario_id, scenario_name, scenario_type, is_active) VALUES
('ZZSC','ZZ actual','actual',1),
('ZZBUD','ZZ budget','budget',1);
INSERT INTO epm_gold.consolidation_groups (consolidation_group, data_area_id, entity_name, reporting_currency) VALUES
('ZZG','','ZZ Group','USD'),
('ZZG','ZZE1','ZZ E1','USD'),
('ZZG','ZZE4','ZZ E4 associate','USD'),
('ZZG','ZZE6','ZZ E6 sold last year','USD'),
('ZZG','ZZE7','ZZ E7 unresolved','USD'),
('ZZG','ZZE8','ZZ E8 not consolidated','USD');
INSERT INTO epm_gold.gold_entity_ownership (consolidation_group, data_area_id, fiscal_year, fiscal_period, period_date, chain_depth, owner_group, has_complete_chain, outside_ownership_window, effective_ownership_pct, direct_ownership_pct, consolidation_method) VALUES
('ZZG','ZZE1',2026,1,'2026-01-31',1,'ZZG',1,0,0.7,0.7,'full'),
('ZZG','ZZE4',2026,1,'2026-01-31',1,'ZZG',1,0,0.3,0.3,'equity'),
('ZZG','ZZE6',2026,1,'2026-01-31',1,'ZZG',0,1,0,0,'none'),
('ZZG','ZZE7',2026,1,'2026-01-31',2,'ZZG',0,0,0.6,0.6,'full'),
('ZZG','ZZE8',2026,1,'2026-01-31',1,'ZZG',1,0,0.1,0.1,'none');
INSERT INTO epm_gold.gold_cost_allocation_pnl (scenario_id, data_area_id, fiscal_year, fiscal_period, allocation_dimension, member, main_account, currency, booked, allocated, after, runs) VALUES
('ZZSC','ZZE1',2026,1,'dim_cost_center','ZZIT','ZZ6000','EUR',1000,-1000,0,['ZZR1']),
('ZZSC','ZZE1',2026,1,'dim_cost_center','ZZSA','ZZ6000','EUR',0,1000,1000,['ZZR1']),
('ZZSC','ZZE4',2026,1,'dim_cost_center','ZZIT','ZZ6000','EUR',200,-200,0,['ZZR5']),
('ZZSC','ZZE4',2026,1,'dim_cost_center','ZZSA','ZZ6000','EUR',0,200,200,['ZZR5']),
('ZZBUD','ZZE1',2026,1,'dim_cost_center','ZZIT','ZZ6000','EUR',900,-900,0,['ZZR6']),
('ZZBUD','ZZE1',2026,1,'dim_cost_center','ZZSA','ZZ6000','EUR',0,900,900,['ZZR6']),
('ZZSC','ZZE5',2026,1,'dim_cost_center','ZZIT','ZZ6000','CHF',300,-300,0,['ZZR7']),
('ZZSC','ZZE5',2026,1,'dim_cost_center','ZZSA','ZZ6000','CHF',0,300,300,['ZZR7']),
('ZZSC','ZZE6',2026,1,'dim_cost_center','ZZIT','ZZ6000','EUR',100,-100,0,['ZZR8']),
('ZZSC','ZZE6',2026,1,'dim_cost_center','ZZSA','ZZ6000','EUR',0,100,100,['ZZR8']),
('ZZSC','ZZE7',2026,1,'dim_cost_center','ZZIT','ZZ6000','EUR',150,-150,0,['ZZR9']),
('ZZSC','ZZE7',2026,1,'dim_cost_center','ZZSA','ZZ6000','EUR',0,150,150,['ZZR9']),
('ZZSC','ZZE8',2026,1,'dim_cost_center','ZZIT','ZZ6000','EUR',250,-250,0,['ZZR10']),
('ZZSC','ZZE8',2026,1,'dim_cost_center','ZZSA','ZZ6000','EUR',0,250,250,['ZZR10']);
