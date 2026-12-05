-- konsolidat#209, option B (decided by Deepak Pai, 27 Nov 2026): the materiality floor is the GROUP'S,
-- declared on its root row or half the minor unit of its reporting currency, never one constant for
-- every group.
--
-- gold_ic_unmatched lists an intercompany balance with no partner only when it is at or above the
-- floor. Under the old two-decimal constant a JPY group listed a 0.4-yen rounding residue (there is no such
-- amount: the smallest yen is 1) while a three-decimal group had its 0.004 swallowed. This test reads
-- the model's output against the same per-group floor the model must use: a listed row below its
-- group's floor is a row the model judged at some other floor.
--
-- The floor comes from materiality_floor(consolidation_group) (macros/materiality.sql), so a group
-- in the output with no resolvable floor ERRORS here as it does in the model, naming this issue;
-- assert_materiality_floor_resolved lists such groups.
--
-- Error severity: a listed sub-floor amount is a false exception on the intercompany report, and a
-- swallowed above-floor amount (the three-decimal case) is a real one hidden; the two-currency fixture
-- covers both directions.
-- Fixtures: test_fixtures/assert_ic_unmatched_respects_materiality_floor.two_currencies.sql (build:
-- a JPY group and a USD group, pass), test_fixtures/assert_ic_unmatched_respects_materiality_floor.must_flag.sql
-- (a seeded 0.4-yen row: 1 result).
select
    consolidation_group,
    fiscal_year,
    fiscal_period,
    data_area_id,
    main_account,
    unmatched_amount,
    {{ materiality_floor('consolidation_group') }} as group_floor
from {{ ref('gold_ic_unmatched') }}
where abs(unmatched_amount) < {{ materiality_floor('consolidation_group') }}
