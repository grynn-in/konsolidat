{{
    config(
        materialized='table',
        engine='MergeTree()',
        order_by='tuple()'
    )
}}

{# konsol#552 D2 (Q2 b, konsol#552): the budget's own copy of the ownership exit events.

   Rule #358 F1 (tests/test_consolidation_core_exits_relation.py): a tag:domain:scenarios build must not read
   gold_ownership_exits, an actuals table that build never makes. This model is tagged domain:scenarios and reads
   sources only, through macros/ownership_exits(include_disposals=true).

   One difference from gold_ownership_exits: that model leaves out a link ended by a Business Disposal of E, since
   the actuals disposal journal derecognises it. The budget has no disposal journal, so those ends are kept here
   and labelled exit_kind = 'disposal'; every other exit is 'bare'. The layer posts a 'disposal' end against
   disposal_gain_loss_account.

   konsol#660 B1, task T1: a Business Disposal of E that keeps a stake is a 'disposal' exit of E here too, cut on the
   disposal date: one kept at 'equity' (E is still live, as an associate) is an event, and one kept at 'none' now
   carries its cut (macros/ownership_exits.sql, "The budget's own disposal").

   konsolidat#310 K2.4d: include_retained_steps=false. The actuals take a descendant's step to equity under an
   ancestor's retained 'equity' stake as an exit; the budget does not until konsol#660 B1 decides how its exit layer
   treats a stake kept, so the budget's events are unchanged.

   One row per exit event: the columns of gold_ownership_exits, plus exit_kind. #}

select
    x.consolidation_group as consolidation_group,
    x.data_area_id as data_area_id,
    x.fiscal_year as fiscal_year,
    x.fiscal_period as fiscal_period,
    x.out_fiscal_year as out_fiscal_year,
    x.out_fiscal_period as out_fiscal_period,
    x.previous_fiscal_year as previous_fiscal_year,
    x.previous_fiscal_period as previous_fiscal_period,
    x.method_before as method_before,
    x.share_before as share_before,
    x.end_date as end_date,
    x.cut_date as cut_date,
    x.own_link_ended as own_link_ended,
    x.exit_kind as exit_kind
from {{ ownership_exits(include_disposals=true, include_retained_steps=false) }} as x
