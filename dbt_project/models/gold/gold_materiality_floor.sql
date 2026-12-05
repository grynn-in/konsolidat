{{
    config(
        engine='MergeTree()',
        order_by='consolidation_group'
    )
}}

{# konsolidat#209, option B (decided by Deepak Pai, 27 Nov 2026): the inspection
   record of the materiality floor, one row per consolidation group.

   The floor itself is resolved per group inside every comparison
   (materiality_floor(group_expr), macros/materiality.sql); this table is what
   a person reads to see what it resolved to, and why. The 18 Sep 2026 decision
   asked for the effective floor to be "written into the build's vars and
   log"; with option B there is no var, and this table is the record instead.

   Columns:
     currency         the root row's reporting currency ('' when none)
     minor_unit       ISO Currency.minor_unit of that currency (0 when unresolved)
     declared_floor   the root row's materiality_floor (0 = blank)
     default_floor    half a minor unit of the reporting currency (0 when unresolved)
     effective_floor  what every comparison uses: declared when > 0, else default
     floor_source     'declared' | 'currency minor unit' | 'unresolved'
     resolved         1 when the group has a floor, 0 when it does not
     problem          why not: no root row; no reporting currency on the root
                      row; or a reporting currency with no currencies row

   The resolved rows ARE group_materiality_floors(): the same relation the
   comparisons read, so this table cannot disagree with them. The unresolved
   rows are the groups the comparisons would throw on; assert_materiality_floor_resolved
   refuses the build with them. A declared floor on a group whose currency
   is unresolved is still unresolved: a reporting-currency figure with no
   currency on record has no meaning (and nothing else can consolidate the
   group either). join_use_nulls=0: the unresolved rows come from NOT IN and
   a per-group aggregate (countIf / anyIf), never from a LEFT JOIN miss. #}

with roots as (
    select
        consolidation_group,
        countIf(data_area_id = '') as root_rows,
        anyIf(reporting_currency, data_area_id = '') as currency,
        toFloat64(anyIf(materiality_floor, data_area_id = '')) as declared_floor
    from {{ source('epm_gold', 'consolidation_groups') }}
    group by consolidation_group
),

floors as (
    select * from {{ group_materiality_floors() }}
)

select
    f.consolidation_group as consolidation_group,
    f.currency as currency,
    f.minor_unit as minor_unit,
    f.declared_floor as declared_floor,
    f.default_floor as default_floor,
    f.effective_floor as effective_floor,
    f.floor_source as floor_source,
    toUInt8(1) as resolved,
    '' as problem
from floors as f

union all

select
    r.consolidation_group as consolidation_group,
    r.currency as currency,
    toInt32(0) as minor_unit,
    r.declared_floor as declared_floor,
    toFloat64(0) as default_floor,
    toFloat64(0) as effective_floor,
    'unresolved' as floor_source,
    toUInt8(0) as resolved,
    multiIf(
        r.root_rows = 0, 'no root row (data_area_id = '''') declares the group''s reporting currency',
        r.currency = '', 'the root row declares no reporting currency',
        concat('reporting currency ', r.currency, ' has no currencies row (ISO Currency.minor_unit)')
    ) as problem
from roots as r
where r.consolidation_group not in (select consolidation_group from floors)
