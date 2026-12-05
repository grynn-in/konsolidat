{{ config(severity='warn') }}
-- konsolidat#294 (Deepak Pai, 27 November 2026 — option A): what is left of the retired
-- assert_equity_rate_coverage (konsolidat#120(b), #232).
--
-- A `historical_equity_rates` row whose (consolidation_group, data_area_id) matches no
-- entity node is a dead rate: no model can reference it, and the user who typed it
-- expects it to be honoured. konsol's Historical Equity Rate doctype refuses an unknown
-- group and an unknown entity independently but not the pair, so this is the only guard
-- on the pair.
--
-- The coverage half (an entity holding historical equity with no rate) is
-- assert_declared_historical_has_a_rate, which resolves coverage on the keys the model
-- resolves the rate on (owner group, entity, account, to_currency, as-of date).
--
-- Warn, as the retired test was: the row is master data, and a dead rate changes no
-- number. Tranches of the actuals Rate Set only (konsol#348 S4 W2).
with scoped as (
    select distinct consolidation_group, data_area_id
    from {{ source('epm_gold', 'consolidation_groups') }}
    where data_area_id != ''
),

rates as (
    select distinct consolidation_group, data_area_id
    from {{ source('epm_staging', 'historical_equity_rates') }}
    where {{ actuals_rate_set_predicate() }}
)

select
    consolidation_group,
    data_area_id,
    'orphan_equity_rate' as reason
from rates
where (consolidation_group, data_area_id) not in (
    select consolidation_group, data_area_id from scoped
)
