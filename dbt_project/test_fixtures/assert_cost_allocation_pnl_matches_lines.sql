-- konsol#269 option E stage B clean fixture: the allocated P&L carries every line once.
-- Slice ZZSC/ZZE1 2026 P1 on dim_cost_center. Run ZZR1 is the step-down of the
-- conserved fixture (IT 1,000 -> HR 200 / P1 500 / P2 300; HR passes 100 / 100 and
-- sends its own 400 as 250 / 150): per member on ZZ6000 IT -1,000, HR -400, P1 850,
-- P2 550. Run ZZR2 moves 30 more from IT to P1, so IT and P1 carry both runs. The
-- revenue row P1/ZZ4000 has no line: allocated 0, runs [], and it is not flagged.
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
('ZZSC','ZZE1',2026,1,'dim_cost_center','ZZIT','ZZ6000','ZZC',1030,-1030,0,['ZZR1','ZZR2']),
('ZZSC','ZZE1',2026,1,'dim_cost_center','ZZHR','ZZ6000','ZZC',400,-400,0,['ZZR1']),
('ZZSC','ZZE1',2026,1,'dim_cost_center','ZZP1','ZZ6000','ZZC',0,880,880,['ZZR1','ZZR2']),
('ZZSC','ZZE1',2026,1,'dim_cost_center','ZZP2','ZZ6000','ZZC',0,550,550,['ZZR1']),
('ZZSC','ZZE1',2026,1,'dim_cost_center','ZZP1','ZZ4000','ZZC',-5000,0,-5000,[]);
