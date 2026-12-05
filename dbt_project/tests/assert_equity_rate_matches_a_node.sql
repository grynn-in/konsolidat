-- A Historical Equity Rate names a (group, entity) pair that is an entity node of
-- that group; a rate keyed to a pair no node matches is dead, and is named here.
--
-- konsolidat#294, option A, decided by Deepak Pai, 27 Nov 2026. This is the
-- `orphan_equity_rate` clause of the retired assert_equity_rate_coverage, kept as
-- a test of its own. The rest of that test asked "does this entity have a rate for
-- its group" with no account, period or currency: since konsol#374 (b) a rate is
-- keyed by to_currency and the model joins on it, so the coarse check passed while
-- a sub-group presenting in EUR under a USD parent had a rate in one currency
-- only. assert_declared_historical_has_a_rate resolves coverage on exactly the
-- model's keys (owner group, entity, account, to_currency, as-of the declared
-- period date), so the coarse copy was retired rather than re-keyed. Rejected: B
-- (re-key it with two-currency fixtures: two warn tests for one gap), C (retire
-- outright: a dead rate row is then never named anywhere).
--
-- Why this clause survives: it is the only (group, entity) PAIR guard. konsol's
-- Historical Equity Rate refuses an unknown group and an unknown entity separately
-- (and a to_currency no consolidating group presents in), but not the pair
-- (konsolidat#130: the two reference checks diverged, so the pair was left out).
-- A rate the user typed under the wrong group is accepted, matches no node, and
-- no model reads it: the equity it was meant for falls back to the closing rate
-- with nothing said. Severity warn, as the clause always was: master data with a
-- defined fallback, not a broken ledger.
--
-- Grain: one row per dead (group, entity) pair, whatever the tranches, accounts,
-- currencies or Rate Sets under it. This reader judges every Rate Set: a rate on
-- a pair that is no node is dead in any set, a budget's as much as the actuals.
-- (The retired coverage clause read the actuals set only, because coverage is
-- judged per set; a node check is not. tests/test_rate_set_filter.py accepts a
-- reader that says so here instead of using the set predicate.)
--
-- Nodes are the entity rows of epm_gold.consolidation_groups (data_area_id != '');
-- the rollup row carries no entity. Fixtures:
--   test_fixtures/assert_equity_rate_matches_a_node.must_flag.sql — ZZGRP/ZZXX, two
--       tranches, no node: flagged once.
--   test_fixtures/assert_equity_rate_matches_a_node.sql — every rate under a node.

{{ config(severity='warn') }}

with nodes as (
    select distinct consolidation_group, data_area_id
    from {{ source('epm_gold', 'consolidation_groups') }}
    where data_area_id != ''
),

rates as (
    select distinct consolidation_group, data_area_id
    from {{ source('epm_staging', 'historical_equity_rates') }}
)

select
    r.consolidation_group,
    r.data_area_id,
    'orphan_equity_rate' as reason
from rates as r
where (r.consolidation_group, r.data_area_id) not in (
    select consolidation_group, data_area_id from nodes
)
