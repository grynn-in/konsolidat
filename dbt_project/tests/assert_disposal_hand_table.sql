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
-- PR #424 review finding 1: a disposal reverses only the CURRENT holding. Fixtures .reentry_after_disposal (ZZRE:
--   holding 1 sold in P2, re-acquired in P4, sold again in P5) and .reentry_after_exit (ZZRX: holding 1 ended bare in
--   P2): the P5 journal reverses holding 2 only, line 0 ZZ1100 -1,820 | ZZ2100 +780, 101 -700, 103 +40, 111 +1,900,
--   199 -200 (each fixture's header works it out). Without the lower bound both flagged 5 lines.
-- PR #424 re-review finding 1: .reentry_after_year_end_exit (ZZRY: holding 1 ended bare on 31 Dec, a P14 row while
--   still held) bounds the disposal from the exit's period P + 1, not its first period out F, so the P14 row the exit
--   journal left is reversed too: line 0 ZZ1100 -1,200 | ZZ2100 +400, 111 +900, 199 -100.
-- PR #424 review finding 4: .acquired_mid_history (ZZRM) is a subsidiary acquired mid-history by a Business
--   Combination (opening balances, goodwill amortised, FVA) and sold 100%: line 0 is the IFRS carrying amount at the
--   disposal date and the gain is IFRS 10.B98's (header).
-- PR #424 review finding 3 (X25, konsolidat#371): .opening_balance_rate_change (ZZRF) pins the CURRENT lines 0 and
--   103 for a foreign subsidiary acquired mid-history whose rate moves after the acquisition. Each is short by
--   OB x (C(disposal) - C(acquisition)) = 80 because the core does not re-translate the acquired opening balance;
--   the gain is right. When the core is fixed, these two lines change here and line 199 does not.
-- konsolidat#310 K2.3 (Q3 B; Deepak Pai, 5 Dec 2026): a disposal that keeps a stake posts the full derecognition
--   (lines 0, 101-104 as for a full sale) and books the stake kept at fair value on the root's
--   retained_interest_account, line 106, for method 'equity' and 'none' alike; line 199 absorbs it.
--   .retained_equity (ZZRA, fixture A): 100% held, 70% sold for 840, 30% kept at 360. Line 0 ZZ1100 -1,250 |
--     ZZ2100 +250, 103 CTA +50, 106 ZZ3600 +360, 111 ZZ1000 +840, 199 ZZ4950 -250.
--   .retained_none (ZZRA, method 'none'): the same lines on the same account.
--   .retained_partly_owned (ZZRC, fixture C): 70% held, NCI 300, 40% sold for 480, 30% kept at 288 EUR x 1.25 = 360.
--     Line 0 -1,250 | +250, 103 CTA +35, 104 ZZ3400 +300, 106 ZZ3600 +360, 111 ZZ1000 +480, 199 ZZ4950 -175.
--   .retained_pro_rate (ZZRP, review finding 4): fixture A under 'Pro-rate by days', sold on 2026-02-14 (14 of 28 days
--     after it): as .retained_equity plus line 105 ZZ4000 +25 (half of P2's revenue of -50), and 199 ZZ4950 -275.
--   Sign convention as fixture B: Dr positive, a gain is a negative line 199. On the base every line of the three
--   flagged: the journal posted nothing for a disposal that keeps a stake.
-- konsolidat#310 K2.3 review round 2, finding 5: the period after the sale, for .retained_equity only (ZZRA kept at
--   'equity'). In FY2026 P3 gold_fully_consolidated_tb carries ZZRA on the equity-method layer alone, EQ_INVEST +30 |
--   EQ_INCOME -30 (30% of P3's profit of 80 EUR x 1.25 = 100 USD), and no layer-1 ('entity') row: had ZZRA been
--   consolidated line by line in P3, its 'entity' rows (ZZ1100 +100 | ZZ4000 -100) would be extra rows here. Judged
--   per (layer, account) summed over every slice, rows that net to 0 left out; column layer names the layer
--   ('disposal journal' for every journal line above).
-- Method: a two-sided multiset diff. Expected rows tag +1, the model's tag -1; a key whose tags do not cancel is a
-- missing or an extra line, and a key on both sides whose amounts differ by more than materiality_floor() is a
-- wrong amount. No EXCEPT (konsolidat#361). Only the groups and entities in the expected table are judged, and each
-- fixture's block applies only where its entity has a Business Disposal, so other fixtures and sites are unaffected.
{{ config(severity='error', enabled=var('fixture_tests', false)) }}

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

    union all

    -- reentry_after_disposal (ZZRE): BD1 in P2 takes holding 1 out; BD2 in P5 reverses holding 2 only
    select * from (
        select 'ZZRG' as consolidation_group, 'ZZRE' as data_area_id, toUInt16(2026) as fiscal_year,
               toUInt16(2) as fiscal_period, toUInt16(0) as line_no, 'ZZ1100' as main_account,
               toFloat64(-1375) as amount
        union all select 'ZZRG', 'ZZRE', 2026, 2, 0, 'ZZ2100', 375
        union all select 'ZZRG', 'ZZRE', 2026, 2, 101, 'ZZ1800', -540
        union all select 'ZZRG', 'ZZRE', 2026, 2, 103, 'CTA', 40
        union all select 'ZZRG', 'ZZRE', 2026, 2, 111, 'ZZ1000', 1600
        union all select 'ZZRG', 'ZZRE', 2026, 2, 199, 'ZZ4950', -100
        union all select 'ZZRG', 'ZZRE', 2026, 5, 0, 'ZZ1100', -1820
        union all select 'ZZRG', 'ZZRE', 2026, 5, 0, 'ZZ2100', 780
        union all select 'ZZRG', 'ZZRE', 2026, 5, 101, 'ZZ1800', -700
        union all select 'ZZRG', 'ZZRE', 2026, 5, 103, 'CTA', 40
        union all select 'ZZRG', 'ZZRE', 2026, 5, 111, 'ZZ1000', 1900
        union all select 'ZZRG', 'ZZRE', 2026, 5, 199, 'ZZ4950', -200
    )
    where 'ZZRE' in (select disposed_entity from {{ source('epm_staging', 'business_disposals') }})

    union all

    -- reentry_after_exit (ZZRX): holding 1 ended bare (the exit journal's), BD2 in P5 reverses holding 2 only
    select * from (
        select 'ZZRG' as consolidation_group, 'ZZRX' as data_area_id, toUInt16(2026) as fiscal_year,
               toUInt16(5) as fiscal_period, toUInt16(0) as line_no, 'ZZ1100' as main_account,
               toFloat64(-1820) as amount
        union all select 'ZZRG', 'ZZRX', 2026, 5, 0, 'ZZ2100', 780
        union all select 'ZZRG', 'ZZRX', 2026, 5, 101, 'ZZ1800', -700
        union all select 'ZZRG', 'ZZRX', 2026, 5, 103, 'CTA', 40
        union all select 'ZZRG', 'ZZRX', 2026, 5, 111, 'ZZ1000', 1900
        union all select 'ZZRG', 'ZZRX', 2026, 5, 199, 'ZZ4950', -200
    )
    where 'ZZRX' in (select disposed_entity from {{ source('epm_staging', 'business_disposals') }})
    union all

    -- reentry_after_year_end_exit (ZZRY): holding 1 ended on a year's last day, so its FY2025 P14 row is still
    -- carried after the exit journal; the P3 disposal reverses it with holding 2
    select * from (
        select 'ZZRG' as consolidation_group, 'ZZRY' as data_area_id, toUInt16(2026) as fiscal_year,
               toUInt16(3) as fiscal_period, toUInt16(0) as line_no, 'ZZ1100' as main_account,
               toFloat64(-1200) as amount
        union all select 'ZZRG', 'ZZRY', 2026, 3, 0, 'ZZ2100', 400
        union all select 'ZZRG', 'ZZRY', 2026, 3, 111, 'ZZ1000', 900
        union all select 'ZZRG', 'ZZRY', 2026, 3, 199, 'ZZ4950', -100
    )
    where 'ZZRY' in (select disposed_entity from {{ source('epm_staging', 'business_disposals') }})

    union all

    -- acquired_mid_history (ZZRM): opening balances, goodwill net of amortisation, FVA
    select * from (
        select 'ZZRG' as consolidation_group, 'ZZRM' as data_area_id, toUInt16(2026) as fiscal_year,
               toUInt16(5) as fiscal_period, toUInt16(0) as line_no, 'ZZ1100' as main_account,
               toFloat64(-996) as amount
        union all select 'ZZRG', 'ZZRM', 2026, 5, 0, 'ZZ1420', -480
        union all select 'ZZRG', 'ZZRM', 2026, 5, 0, 'ZZ2100', 360
        union all select 'ZZRG', 'ZZRM', 2026, 5, 101, 'ZZ1800', -1000
        union all select 'ZZRG', 'ZZRM', 2026, 5, 102, 'ZZ1900', -300
        union all select 'ZZRG', 'ZZRM', 2026, 5, 111, 'ZZ1000', 2700
        union all select 'ZZRG', 'ZZRM', 2026, 5, 199, 'ZZ4950', -284
    )
    where 'ZZRM' in (select disposed_entity from {{ source('epm_staging', 'business_disposals') }})

    union all

    -- opening_balance_rate_change (ZZRF): the CURRENT values under X25; lines 0 and 103 are each 80 short of the
    -- correct ones (ZZ1100 -1,079, ZZ1420 -520, ZZ2100 +390, CTA +90), and the gain is right
    select * from (
        select 'ZZRG' as consolidation_group, 'ZZRF' as data_area_id, toUInt16(2026) as fiscal_year,
               toUInt16(5) as fiscal_period, toUInt16(0) as line_no, 'ZZ1100' as main_account,
               toFloat64(-1009) as amount
        union all select 'ZZRG', 'ZZRF', 2026, 5, 0, 'ZZ1420', -480
        union all select 'ZZRG', 'ZZRF', 2026, 5, 0, 'ZZ2100', 360
        union all select 'ZZRG', 'ZZRF', 2026, 5, 103, 'CTA', 10
        union all select 'ZZRG', 'ZZRF', 2026, 5, 111, 'ZZ1000', 1300
        union all select 'ZZRG', 'ZZRF', 2026, 5, 199, 'ZZ4950', -181
    )
    where 'ZZRF' in (select disposed_entity from {{ source('epm_staging', 'business_disposals') }})

    union all

    -- retained_equity / retained_none (ZZRA, fixture A): 100% held, 70% sold, 30% kept at fair value 360 (line 106)
    select * from (
        select 'ZZRG' as consolidation_group, 'ZZRA' as data_area_id, toUInt16(2026) as fiscal_year,
               toUInt16(2) as fiscal_period, toUInt16(0) as line_no, 'ZZ1100' as main_account,
               toFloat64(-1250) as amount
        union all select 'ZZRG', 'ZZRA', 2026, 2, 0, 'ZZ2100', 250
        union all select 'ZZRG', 'ZZRA', 2026, 2, 103, 'CTA', 50
        union all select 'ZZRG', 'ZZRA', 2026, 2, 106, 'ZZ3600', 360
        union all select 'ZZRG', 'ZZRA', 2026, 2, 111, 'ZZ1000', 840
        union all select 'ZZRG', 'ZZRA', 2026, 2, 199, 'ZZ4950', -250
    )
    where 'ZZRA' in (select disposed_entity from {{ source('epm_staging', 'business_disposals') }})

    union all

    -- retained_partly_owned (ZZRC, fixture C): 70% held, 40% sold, 30% kept at 288 EUR x 1.25 = 360 (line 106)
    select * from (
        select 'ZZRG' as consolidation_group, 'ZZRC' as data_area_id, toUInt16(2026) as fiscal_year,
               toUInt16(2) as fiscal_period, toUInt16(0) as line_no, 'ZZ1100' as main_account,
               toFloat64(-1250) as amount
        union all select 'ZZRG', 'ZZRC', 2026, 2, 0, 'ZZ2100', 250
        union all select 'ZZRG', 'ZZRC', 2026, 2, 103, 'CTA', 35
        union all select 'ZZRG', 'ZZRC', 2026, 2, 104, 'ZZ3400', 300
        union all select 'ZZRG', 'ZZRC', 2026, 2, 106, 'ZZ3600', 360
        union all select 'ZZRG', 'ZZRC', 2026, 2, 111, 'ZZ1000', 480
        union all select 'ZZRG', 'ZZRC', 2026, 2, 199, 'ZZ4950', -175
    )
    where 'ZZRC' in (select disposed_entity from {{ source('epm_staging', 'business_disposals') }})

    union all

    -- retained_pro_rate (ZZRP, fixture A under 'Pro-rate by days', sold 2026-02-14): line 105 takes back the half of
    -- P2's revenue earned after the disposal date, and line 199 absorbs it
    select * from (
        select 'ZZRG' as consolidation_group, 'ZZRP' as data_area_id, toUInt16(2026) as fiscal_year,
               toUInt16(2) as fiscal_period, toUInt16(0) as line_no, 'ZZ1100' as main_account,
               toFloat64(-1250) as amount
        union all select 'ZZRG', 'ZZRP', 2026, 2, 0, 'ZZ2100', 250
        union all select 'ZZRG', 'ZZRP', 2026, 2, 103, 'CTA', 50
        union all select 'ZZRG', 'ZZRP', 2026, 2, 105, 'ZZ4000', 25
        union all select 'ZZRG', 'ZZRP', 2026, 2, 106, 'ZZ3600', 360
        union all select 'ZZRG', 'ZZRP', 2026, 2, 111, 'ZZ1000', 840
        union all select 'ZZRG', 'ZZRP', 2026, 2, 199, 'ZZ4950', -275
    )
    where 'ZZRP' in (select disposed_entity from {{ source('epm_staging', 'business_disposals') }})

),

actual as (
    select consolidation_group, data_area_id, toUInt16(fiscal_year) as fiscal_year,
           toUInt16(fiscal_period) as fiscal_period, toUInt16(line_no) as line_no,
           toString(main_account) as main_account, toFloat64(adjustment_amount) as amount
    from {{ ref('gold_business_disposal_journal') }}
    where consolidation_group in (select consolidation_group from expected)
      and data_area_id in (select data_area_id from expected)
),

{# review round 2, finding 5: .retained_equity's period after the sale, by layer, on gold_fully_consolidated_tb #}
expected_after as (
    select * from (
        select 'ZZRG' as consolidation_group, 'ZZRA' as data_area_id, toUInt16(2026) as fiscal_year,
               toUInt16(3) as fiscal_period, 'equity_method' as layer, 'EQ_INVEST' as main_account,
               toFloat64(30) as amount
        union all select 'ZZRG', 'ZZRA', 2026, 3, 'equity_method', 'EQ_INCOME', -30
    )
    where 'ZZRA' in (
        select disposed_entity from {{ source('epm_staging', 'business_disposals') }}
        where retained_interest_method = 'equity'
    )
),

actual_after as (
    select consolidation_group, data_area_id, toUInt16(fiscal_year) as fiscal_year,
           toUInt16(fiscal_period) as fiscal_period, toString(adjustment_type) as layer,
           toString(main_account) as main_account, sum(toFloat64(amount)) as layer_amount
    from {{ ref('gold_fully_consolidated_tb') }}
    where (consolidation_group, data_area_id, toUInt16(fiscal_year), toUInt16(fiscal_period)) in (
        select consolidation_group, data_area_id, fiscal_year, fiscal_period from expected_after
    )
    group by consolidation_group, data_area_id, fiscal_year, fiscal_period, adjustment_type, main_account
    having abs(layer_amount) > {{ materiality_floor() }}
),

tagged as (
    select consolidation_group, data_area_id, fiscal_year, fiscal_period, 'disposal journal' as layer, line_no,
           main_account, amount, toInt8(1) as tag
    from expected

    union all

    select consolidation_group, data_area_id, fiscal_year, fiscal_period, 'disposal journal' as layer, line_no,
           main_account, amount, toInt8(-1) as tag
    from actual

    union all

    select consolidation_group, data_area_id, fiscal_year, fiscal_period, layer, toUInt16(0) as line_no,
           main_account, amount, toInt8(1) as tag
    from expected_after

    union all

    select consolidation_group, data_area_id, fiscal_year, fiscal_period, layer, toUInt16(0) as line_no,
           main_account, layer_amount as amount, toInt8(-1) as tag
    from actual_after
)

select
    consolidation_group, data_area_id, fiscal_year, fiscal_period, layer, line_no, main_account,
    sumIf(amount, tag = 1) as expected_amount,
    sumIf(amount, tag = -1) as actual_amount,
    sum(tag) as net_rows
from tagged
group by consolidation_group, data_area_id, fiscal_year, fiscal_period, layer, line_no, main_account
having sum(tag) != 0
    or abs(sumIf(amount, tag = 1) - sumIf(amount, tag = -1)) > {{ materiality_floor() }}
order by consolidation_group, data_area_id, fiscal_year, fiscal_period, layer, line_no, main_account
