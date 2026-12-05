-- konsolidat#310 Q3 B (decided 22 Nov 2026 by Deepak Pai; build questions 5 Dec 2026): one rule for what the group
-- carries for an entity (macro carried_amounts()), read by gold_ownership_exit_journal and
-- gold_business_disposal_journal. assert_disposal_journal_balances proves a disposal journal sums to zero; it does
-- not prove WHICH lines it posts. This test pins each line of the disposal journal to a hand value, by
-- (group, entity, year, period, line_no, account, amount).
-- Severity ERROR: a wrong disposal line is a wrong gain or loss and a wrong consolidated balance sheet.
-- Fixture: test_fixtures/assert_disposal_hand_table.sql (must pass), .must_flag.sql (flags 2).
--   Fixture B (task list tasks-retained-310.md): ZZRB, held 70% full by ZZRG and sold in full (70%) for 840 on
--   2026-02-28 (FY2026 P2). Hand values (group currency USD; the fixture's header works them out):
--     line 0   ZZ1100 -1,250 | ZZ2100 +250       net assets 1,000 derecognised
--     line 103 CTA +35                            the group's 70% of the CTA of -50 (IAS 21.48B); the
--                                                 minority's 15 leaves inside the NCI
--     line 104 ZZ3400 +300                        the cumulative NCI: 270 at acquisition + 30 attributed
--                                                 (IFRS 10.B98(a)(ii))
--     line 111 ZZ1000 +840                        proceeds
--     line 199 ZZ4950 -175                        gain 175 = 840 - (1,000 - 300) + 35
-- Method: a two-sided multiset diff. Expected rows tag +1, the model's tag -1; a key whose tags do not cancel is a
-- missing or an extra line, and a key on both sides whose amounts differ by more than materiality_floor() is a
-- wrong amount. No EXCEPT (konsolidat#361). Only the groups and entities in the expected table are judged, and the
-- expected table applies only where the fixture's entity ZZRB exists, so other fixtures and sites are unaffected.
{{ config(severity='error') }}

with expected as (
    select * from (
        select 'ZZRG' as consolidation_group, 'ZZRB' as data_area_id, toUInt16(2026) as fiscal_year,
               toUInt16(2) as fiscal_period, toUInt16(0) as line_no, 'ZZ1100' as main_account,
               toFloat64(-1250) as amount
        union all select 'ZZRG', 'ZZRB', 2026, 2, 0, 'ZZ2100', 250
        union all select 'ZZRG', 'ZZRB', 2026, 2, 103, 'CTA', 35
        union all select 'ZZRG', 'ZZRB', 2026, 2, 104, 'ZZ3400', 300
        union all select 'ZZRG', 'ZZRB', 2026, 2, 111, 'ZZ1000', 840
        union all select 'ZZRG', 'ZZRB', 2026, 2, 199, 'ZZ4950', -175
    )
    where 'ZZRB' in (select disposed_entity from {{ source('epm_staging', 'business_disposals') }})
),

actual as (
    select consolidation_group, data_area_id, toUInt16(fiscal_year) as fiscal_year,
           toUInt16(fiscal_period) as fiscal_period, toUInt16(line_no) as line_no,
           toString(main_account) as main_account, toFloat64(adjustment_amount) as amount
    from {{ ref('gold_business_disposal_journal') }}
    where consolidation_group in (select consolidation_group from expected)
      and data_area_id in (select data_area_id from expected)
),

tagged as (
    select consolidation_group, data_area_id, fiscal_year, fiscal_period, line_no, main_account, amount,
           toInt8(1) as tag
    from expected

    union all

    select consolidation_group, data_area_id, fiscal_year, fiscal_period, line_no, main_account, amount,
           toInt8(-1) as tag
    from actual
)

select
    consolidation_group, data_area_id, fiscal_year, fiscal_period, line_no, main_account,
    sumIf(amount, tag = 1) as expected_amount,
    sumIf(amount, tag = -1) as actual_amount,
    sum(tag) as net_rows
from tagged
group by consolidation_group, data_area_id, fiscal_year, fiscal_period, line_no, main_account
having sum(tag) != 0
    or abs(sumIf(amount, tag = 1) - sumIf(amount, tag = -1)) > {{ materiality_floor() }}
order by consolidation_group, data_area_id, fiscal_year, fiscal_period, line_no, main_account
