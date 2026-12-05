-- gate: expect assert_cost_allocation_pnl_fact_matches_table flag 7
-- konsol#269 option E stage C must-flag fixture: the allocated P&L table of the worked example
-- (five rows, ZZSC/ZZE1 2026 P1 on dim_cost_center) against a fact that gets four of them wrong:
--   IT/ZZ6000     right: member on the cost centre column, NULL on department   (0 rows)
--   HR/ZZ6000     member written on the department column instead             (2 rows: own_member
--                 NULL in the fact, 'ZZHR' in the table)
--   Sales/ZZ6000  member written on both columns                             (2 rows: members_set 2)
--   Ops/ZZ6000    after 526 for the table's 525                               (2 rows)
--   Sales/ZZ4000  missing from the fact                                      (1 row)
-- The fact is seeded as a table (the gate clones a view's structure without its query), its
-- dimension columns added first in case the cloned structure lacks them.
-- tables epm_gold.gold_cost_allocation_pnl, epm_gold.gold_cost_allocation_pnl_fact
ALTER TABLE epm_gold.gold_cost_allocation_pnl_fact ADD COLUMN IF NOT EXISTS dim_cost_center Nullable(String);
ALTER TABLE epm_gold.gold_cost_allocation_pnl_fact ADD COLUMN IF NOT EXISTS dim_department Nullable(String);
INSERT INTO epm_gold.gold_cost_allocation_pnl (scenario_id, data_area_id, fiscal_year, fiscal_period, allocation_dimension, member, main_account, currency, booked, allocated, after, runs) VALUES
('ZZSC','ZZE1',2026,1,'dim_cost_center','ZZIT','ZZ6000','ZZC',1000,-1000,0,['ZZEP']),
('ZZSC','ZZE1',2026,1,'dim_cost_center','ZZHR','ZZ6000','ZZC',400,-400,0,['ZZEP']),
('ZZSC','ZZE1',2026,1,'dim_cost_center','ZZSA','ZZ6000','ZZC',0,875,875,['ZZEP']),
('ZZSC','ZZE1',2026,1,'dim_cost_center','ZZOP','ZZ6000','ZZC',0,525,525,['ZZEP']),
('ZZSC','ZZE1',2026,1,'dim_cost_center','ZZSA','ZZ4000','ZZC',-5000,0,-5000,[]);
INSERT INTO epm_gold.gold_cost_allocation_pnl_fact (scenario_id, data_area_id, fiscal_year, fiscal_period, main_account, currency, allocation_dimension, runs, dim_cost_center, dim_department, booked_amount, allocated_amount, after_amount) VALUES
('ZZSC','ZZE1',2026,1,'ZZ6000','ZZC','dim_cost_center',['ZZEP'],'ZZIT',NULL,1000,-1000,0),
('ZZSC','ZZE1',2026,1,'ZZ6000','ZZC','dim_cost_center',['ZZEP'],NULL,'ZZHR',400,-400,0),
('ZZSC','ZZE1',2026,1,'ZZ6000','ZZC','dim_cost_center',['ZZEP'],'ZZSA','ZZSA',0,875,875),
('ZZSC','ZZE1',2026,1,'ZZ6000','ZZC','dim_cost_center',['ZZEP'],'ZZOP',NULL,0,525,526);
