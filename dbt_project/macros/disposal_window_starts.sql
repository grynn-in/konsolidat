{# disposal_window_starts(): for every submitted Business Disposal, the first period its derecognition reads.

   konsolidat#310 Q3 B, PR #424 review finding 1. A disposal journal reverses what the group carries for (G, E) through
   the disposal period P. What an earlier derecognition of E in G already reversed is not carried any more, so a
   disposal after a re-entry reverses only the current holding. The lower bound is the greatest of:
     - the period after the previous Business Disposal of (G, E) (its journal reversed everything up to and including
       its period);
     - the period after the latest exit period of (G, E) before P (gold_ownership_exits.fiscal_year /
       fiscal_period, P_x): gold_ownership_exit_journal reversed everything up to and including P_x.
   Both bounds are a period + 1 in ord terms, exactly as gold_ownership_exit_journal's posting_exits.from_ord.
   PR #424 re-review finding 1: the exit bound is P_x + 1, NOT the exit's first period out F. A link ended on a
   year's last day is held through Closing P13, Adjustment P14 and the next Opening P0 (ownership_exits, 'Year
   end'), so F is the next year's first Regular period while P_x is the year's last. The exit journal reverses
   through P_x only, so a layer-1 row in P13, P14 or P0 is still carried after it; P_x + 1 (ord Y013) reads those
   rows and F (ord (Y+1)001) skipped them. Fixture: assert_disposal_hand_table.reentry_after_year_end_exit.
   With neither, 0: all history, as before. gold_ownership_exit_journal bounds its own window the same way
   (posting_exits.from_ord).

   gold_ownership_exits reads sources only (the ownership graph, business_disposals, the calendar), so reading it here
   makes no cycle: gold_ownership_exit_journal reads gold_business_disposal_journal, never the reverse, and
   gold_goodwill_amortisation_journal already reads gold_ownership_exits.

   Readers: gold_business_disposal_journal (line 0 and lines 101-104, carried_amounts()),
   assert_cta_recycled_on_disposal and assert_nci_derecognised_on_disposal.

   Every disposal is listed, with a retained interest or not: each one is a loss of control. The disposal period is
   the Regular period holding disposal_date (deal_period_holds(), lowest tuple), as the journal finds it; a disposal
   outside the declared calendar has no row (row J7's guard names it). ord = fiscal_year x 1000 + fiscal_period.

   One row per disposal: deal, consolidation_group, data_area_id, disposal_ord (P), from_ord. Used as
   `inner join {{ disposal_window_starts() }} as w on w.deal = ...`. A disposal with no earlier disposal or exit
   reads 0 (ifNull, under either join_use_nulls), which is the "none" value. #}
{% macro disposal_window_starts() %}
    (
        with dw_disposals as (
            select
                bd.name as deal,
                any(bd.consolidation_group) as consolidation_group,
                any(bd.disposed_entity) as data_area_id,
                toUInt32(min(toUInt32(fp.fiscal_year) * 1000 + toUInt32(fp.fiscal_period))) as disposal_ord
            from {{ source('epm_staging', 'business_disposals') }} as bd
            cross join {{ source('epm_staging', 'fiscal_periods') }} as fp
            where {{ deal_period_holds('fp', 'bd.disposal_date') }}
            group by bd.name
        ),

        dw_previous_disposal as (
            select
                d.deal as deal,
                toUInt32(max(p.disposal_ord)) as previous_disposal_ord
            from dw_disposals as d
            inner join dw_disposals as p
                on p.consolidation_group = d.consolidation_group
                and p.data_area_id = d.data_area_id
            where p.disposal_ord < d.disposal_ord
            group by d.deal
        ),

        dw_previous_exit as (
            select
                d.deal as deal,
                toUInt32(max(toUInt32(x.fiscal_year) * 1000 + toUInt32(x.fiscal_period))) as previous_exit_ord
            from dw_disposals as d
            inner join {{ ref('gold_ownership_exits') }} as x
                on x.consolidation_group = d.consolidation_group
                and x.data_area_id = d.data_area_id
            where toUInt32(x.fiscal_year) * 1000 + toUInt32(x.fiscal_period) < d.disposal_ord
            group by d.deal
        )

        select
            d.deal as deal,
            d.consolidation_group as consolidation_group,
            d.data_area_id as data_area_id,
            d.disposal_ord as disposal_ord,
            toUInt32(greatest(
                if(ifNull(pd.previous_disposal_ord, 0) = 0, toUInt32(0), toUInt32(ifNull(pd.previous_disposal_ord, 0) + 1)),
                if(ifNull(px.previous_exit_ord, 0) = 0, toUInt32(0), toUInt32(ifNull(px.previous_exit_ord, 0) + 1))
            )) as from_ord
        from dw_disposals as d
        left join dw_previous_disposal as pd
            on pd.deal = d.deal
        left join dw_previous_exit as px
            on px.deal = d.deal
    )
{% endmacro %}
