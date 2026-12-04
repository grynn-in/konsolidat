-- gate: expect assert_cost_allocation_pnl_matches_lines flag 4
-- konsol#269 option E stage B must-flag fixture: the same lines as the clean fixture
-- (ZZR1 step-down, ZZR2 moving 30 from IT to P1), four broken model rows:
--   P2/ZZ6000  allocated 551 for lines summing to 550        (amount differs)
--   HR/ZZ6000  no model row at all for lines summing to -400 (model side 0)
--   IT/ZZ6000  runs ['ZZR1'] where the lines are ZZR1 and ZZR2 (run list differs)
--   P1/ZZ4000  held twice                                    (grain)
-- tables epm_gold.gold_cost_allocation, epm_gold.gold_cost_allocation_pnl
INSERT INTO epm_gold.gold_cost_allocation (run, scenario_id, data_area_id, fiscal_year, fiscal_period, allocation_dimension, main_account, line_type, hop_kind, origin_member, step, sender_member, receiver_member, member, origin_amount, amount) VALUES
('ZZR1','ZZSC','ZZE1',2026,1,'dim_cost_center','ZZ6000','sent','own','ZZIT',1,'ZZIT','ZZHR','ZZIT',1000,-200),
('ZZR1','ZZSC','ZZE1',2026,1,'dim_cost_center','ZZ6000','received','own','ZZIT',1,'ZZIT','ZZHR','ZZHR',1000,200),
('ZZR1','ZZSC','ZZE1',2026,1,'dim_cost_center','ZZ6000','sent','own','ZZIT',1,'ZZIT','ZZP1','ZZIT',1000,-500),
('ZZR1','ZZSC','ZZE1',2026,1,'dim_cost_center','ZZ6000','received','own','ZZIT',1,'ZZIT','ZZP1','ZZP1',1000,500),
('ZZR1','ZZSC','ZZE1',2026,1,'dim_cost_center','ZZ6000','sent','own','ZZIT',1,'ZZIT','ZZP2','ZZIT',1000,-300),
('ZZR1','ZZSC','ZZE1',2026,1,'dim_cost_center','ZZ6000','received','own','ZZIT',1,'ZZIT','ZZP2','ZZP2',1000,300),
('ZZR1','ZZSC','ZZE1',2026,1,'dim_cost_center','ZZ6000','sent','pass','ZZIT',2,'ZZHR','ZZP1','ZZHR',1000,-100),
('ZZR1','ZZSC','ZZE1',2026,1,'dim_cost_center','ZZ6000','received','pass','ZZIT',2,'ZZHR','ZZP1','ZZP1',1000,100),
('ZZR1','ZZSC','ZZE1',2026,1,'dim_cost_center','ZZ6000','sent','pass','ZZIT',2,'ZZHR','ZZP2','ZZHR',1000,-100),
('ZZR1','ZZSC','ZZE1',2026,1,'dim_cost_center','ZZ6000','received','pass','ZZIT',2,'ZZHR','ZZP2','ZZP2',1000,100),
('ZZR1','ZZSC','ZZE1',2026,1,'dim_cost_center','ZZ6000','sent','own','ZZHR',2,'ZZHR','ZZP1','ZZHR',400,-250),
('ZZR1','ZZSC','ZZE1',2026,1,'dim_cost_center','ZZ6000','received','own','ZZHR',2,'ZZHR','ZZP1','ZZP1',400,250),
('ZZR1','ZZSC','ZZE1',2026,1,'dim_cost_center','ZZ6000','sent','own','ZZHR',2,'ZZHR','ZZP2','ZZHR',400,-150),
('ZZR1','ZZSC','ZZE1',2026,1,'dim_cost_center','ZZ6000','received','own','ZZHR',2,'ZZHR','ZZP2','ZZP2',400,150),
('ZZR2','ZZSC','ZZE1',2026,1,'dim_cost_center','ZZ6000','sent','own','ZZIT',1,'ZZIT','ZZP1','ZZIT',30,-30),
('ZZR2','ZZSC','ZZE1',2026,1,'dim_cost_center','ZZ6000','received','own','ZZIT',1,'ZZIT','ZZP1','ZZP1',30,30);
INSERT INTO epm_gold.gold_cost_allocation_pnl (scenario_id, data_area_id, fiscal_year, fiscal_period, allocation_dimension, member, main_account, currency, booked, allocated, after, runs) VALUES
('ZZSC','ZZE1',2026,1,'dim_cost_center','ZZIT','ZZ6000','ZZC',1030,-1030,0,['ZZR1']),
('ZZSC','ZZE1',2026,1,'dim_cost_center','ZZP1','ZZ6000','ZZC',0,880,880,['ZZR1','ZZR2']),
('ZZSC','ZZE1',2026,1,'dim_cost_center','ZZP2','ZZ6000','ZZC',0,551,551,['ZZR1']),
('ZZSC','ZZE1',2026,1,'dim_cost_center','ZZP1','ZZ4000','ZZC',-5000,0,-5000,[]),
('ZZSC','ZZE1',2026,1,'dim_cost_center','ZZP1','ZZ4000','ZZC',-5000,0,-5000,[]);
