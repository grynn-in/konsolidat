-- gate: expect assert_cost_allocation_group_pnl_member_on_own_dimension flag 1
-- konsol#269 option E final stage must-flag: a group view row whose member sits on the wrong
-- dimension column. Both rows allocate on dim_cost_center (a fixture budget dimension). The IT
-- row carries 'ZZIT' on dim_cost_center and NULL elsewhere: right. The Sales row carries 'ZZSA'
-- on dim_department instead: columns_set is 1 as declared, but the own column is NULL, not the
-- member: 1 row. Seeded into the view's table directly, at the fixtures' declared dimensions.
INSERT INTO epm_gold.gold_cost_allocation_group_pnl (consolidation_group, scenario_id, data_area_id, fiscal_year, fiscal_period, allocation_dimension, member, main_account, dim_cost_center, dim_department, currency, group_currency, consolidation_method, ownership_pct, group_share, translation_rate, rate_source, booked_local, allocated_local, after_local, booked_amount, allocated_amount, after_amount, runs) VALUES
('ZZG','ZZSC','ZZE1',2026,1,'dim_cost_center','ZZIT','ZZ6000','ZZIT',NULL,'EUR','USD','full',0.7,1,1.1,'account',1000,-1000,0,1100,-1100,0,['ZZR1']),
('ZZG','ZZSC','ZZE1',2026,1,'dim_cost_center','ZZSA','ZZ6000',NULL,'ZZSA','EUR','USD','full',0.7,1,1.1,'account',0,1000,1000,0,1100,1100,['ZZR1']);
