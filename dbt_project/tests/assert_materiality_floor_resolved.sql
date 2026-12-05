-- konsolidat#209, option B (decided by Deepak Pai, 27 Nov 2026): every consolidation group has a
-- materiality floor, declared on its root row or derived from its reporting currency's ISO minor unit.
--
-- Every comparison in the consolidation reads the floor per group (materiality_floor(group_expr),
-- macros/materiality.sql) and ERRORS when a group that reaches it has none; the error names this issue
-- and gold_materiality_floor. This test is the readable form of the same refusal: one row per group
-- that cannot be resolved, with the reason (no root row; no reporting currency on the root row; a
-- reporting currency with no currencies row). A group with no data never reaches a comparison and
-- would otherwise stay silently unjudgeable; it is named here so the setup gap is fixed before the
-- data arrives.
--
-- Never a default: join_use_nulls=0 would read a missing minor unit as 0 (the JPY scale) and nobody
-- could tell it from a declared one, which is why the model derives the unresolved rows by NOT IN and
-- this test reads its `resolved` flag rather than testing a joined column for ''.
--
-- Error severity: a group judged at a floor nobody declared or derived is the silent fallback
-- konsol#247 forbids.
-- Fixtures: test_fixtures/assert_materiality_floor_resolved.sql (two currencies, one declared: pass),
-- test_fixtures/assert_materiality_floor_resolved.must_flag.sql (3 unresolved groups).
select
    consolidation_group,
    currency,
    declared_floor,
    problem
from {{ ref('gold_materiality_floor') }}
where resolved = 0
