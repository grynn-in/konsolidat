-- konsol#607 (Deepak Pai, 27 Nov 2026), KA1: gold_consolidated_fact carries period_end_amount and
-- ytd_amount beside consolidated_amount, and equals a table worked out by hand.
--   period_end_amount = running sum of consolidated_amount per (data_area_id = group, main_account)
--                       over (fiscal_year, fiscal_period), from inception, up to and including the row.
--   ytd_amount        = the same running sum restarted each fiscal_year (Opening period 0 included).
--   dense: a row for every period in epm_staging.fiscal_periods plus every period that has a movement,
--   from the account's first movement period to the group's last period that has any row.
--   Filler rows carry consolidated_amount 0. No rounding: the fixture's amounts are whole numbers, exact in Float64.
-- The fixture (test_fixtures/assert_consolidated_fact_balances_hand_table.sql) seeds gold_fully_consolidated_tb
-- and epm_staging.fiscal_periods (2025: 1, 2, 3, Closing 13; 2026: 1, 2, 3; period 0 is NOT declared: it
-- enters only because ZZ1000 has an opening amount there). Inputs, by hand:
--   ZZG1 ZZ1000 (cash)     2025 P0 +500 (opening); P1 ZZE1 +6 and ZZE2 +4 (two entities, one key, +10); 2026 P3 +7
--   ZZG1 ZZ1900 (goodwill) 2025 P1 +800 only: a balance carried for ever with no further movement
--   ZZG1 ZZ4000 (revenue)  2025 P1 -100; P2 'entity' -50 and 'ic_elimination' +20 (two adjustment types, one key: -30);
--                          2025 P13 +130 (year-end close reverses the year); 2026 P1 -40
--   ZZG2 ZZ4000            2025 P1 -60; P3 +5       ZZG2 ZZ1000  2025 P1 +300
--   (ZZG1's last row is 2026 P3, from ZZ1000, so every ZZG1 account runs to 2026 P3; ZZG2's last row is
--    2025 P3, so ZZG2 has no P13 and no 2026 rows: the bound is the GROUP's last period, not the site's.
--    Accounts start at their first movement: ZZ4000 and ZZ1900 have no period 0 row.)
-- Expected rows (28):
--   group  account  year period | movement period_end    ytd
--   ZZG1  ZZ4000  2025    1     |     -100       -100   -100
--   ZZG1  ZZ4000  2025    2     |      -30       -130   -130
--   ZZG1  ZZ4000  2025    3     |        0       -130   -130
--   ZZG1  ZZ4000  2025   13     |      130          0      0
--   ZZG1  ZZ4000  2026    1     |      -40        -40    -40
--   ZZG1  ZZ4000  2026    2     |        0        -40    -40
--   ZZG1  ZZ4000  2026    3     |        0        -40    -40
--   ZZG1  ZZ1900  2025    1     |      800        800    800
--   ZZG1  ZZ1900  2025    2     |        0        800    800
--   ZZG1  ZZ1900  2025    3     |        0        800    800
--   ZZG1  ZZ1900  2025   13     |        0        800    800
--   ZZG1  ZZ1900  2026    1     |        0        800      0
--   ZZG1  ZZ1900  2026    2     |        0        800      0
--   ZZG1  ZZ1900  2026    3     |        0        800      0
--   ZZG1  ZZ1000  2025    0     |      500        500    500
--   ZZG1  ZZ1000  2025    1     |       10        510    510
--   ZZG1  ZZ1000  2025    2     |        0        510    510
--   ZZG1  ZZ1000  2025    3     |        0        510    510
--   ZZG1  ZZ1000  2025   13     |        0        510    510
--   ZZG1  ZZ1000  2026    1     |        0        510      0
--   ZZG1  ZZ1000  2026    2     |        0        510      0
--   ZZG1  ZZ1000  2026    3     |        7        517      7
--   ZZG2  ZZ4000  2025    1     |      -60        -60    -60
--   ZZG2  ZZ4000  2025    2     |        0        -60    -60
--   ZZG2  ZZ4000  2025    3     |        5        -55    -55
--   ZZG2  ZZ1000  2025    1     |      300        300    300
--   ZZG2  ZZ1000  2025    2     |        0        300    300
--   ZZG2  ZZ1000  2025    3     |        0        300    300
-- Second hand table, group ZZG3 (konsol#607 review fix, 2 Dec 2026, decided under the standing rule and recorded
-- on konsol#607): a site whose TB files are 'Period movement' or 'Year-to-date movement' gets NO synthesized
-- year-end close from silver_tb_movements, so a P&L account's running sum from inception never resets. Rule: for a
-- P&L account (silver_main_accounts.is_pnl = 1, or a journal_pnl_pseudo_accounts() code such as EQ_INCOME)
-- period_end_amount = ytd_amount; a balance-sheet account keeps the running sum from inception. Fixture
-- test_fixtures/assert_consolidated_fact_balances_hand_table.movement_basis.sql declares FY2025 P1, P2, Closing 13
-- and FY2026 P1, and posts NO row in P13:
--   ZZG3 ZZ4000 (revenue, is_pnl 1)   2025 P1 -100; 2026 P1 -40
--   ZZG3 EQ_INCOME (pseudo-account)  2025 P1 -10 only
--   ZZG3 ZZ1000 (cash, is_pnl 0)      2025 P1 +100 only
-- Expected rows (12):
--   group  account    year period | movement period_end    ytd
--   ZZG3  ZZ4000     2025    1     |     -100       -100   -100
--   ZZG3  ZZ4000     2025    2     |        0       -100   -100
--   ZZG3  ZZ4000     2025   13     |        0       -100   -100
--   ZZG3  ZZ4000     2026    1     |      -40        -40    -40   (the running sum from inception read -140)
--   ZZG3  EQ_INCOME  2025    1     |      -10        -10    -10
--   ZZG3  EQ_INCOME  2025    2     |        0        -10    -10
--   ZZG3  EQ_INCOME  2025   13     |        0        -10    -10
--   ZZG3  EQ_INCOME  2026    1     |        0          0      0   (the running sum from inception read -10)
--   ZZG3  ZZ1000     2025    1     |      100        100    100
--   ZZG3  ZZ1000     2025    2     |        0        100    100
--   ZZG3  ZZ1000     2025   13     |        0        100    100
--   ZZG3  ZZ1000     2026    1     |        0        100      0   (balance sheet: carried, not reset)
-- The first table is unchanged by the rule: its fixture now declares ZZ4000 P&L (is_pnl 1) and ZZ1000, ZZ1900
-- balance sheet, and every ZZ4000 row already had period_end = ytd (the P13 +130 closes FY2025 to 0, so both
-- measures read 0 at P13 and -40 from 2026 P1).
-- A multiset diff (UNION ALL + GROUP BY with +1/-1, never count() over EXCEPT, konsolidat#361) names every
-- row that differs: net +1 expected and missing, -1 produced and not expected.
-- Red before the model change: gold_consolidated_fact has no period_end_amount column, so this test errors.
-- ZZG3 is red on the running-sum-only model (e2b0bd4): ZZ4000 and EQ_INCOME at 2026 P1, 4 results.
-- Vacuous where the fixtures' groups are absent (every real site, and the full CI build): no expected row is
-- built and only the fixtures' groups (ZZG1, ZZG2, ZZG3) are read; each table is expected only when its own
-- group is present. Other fixtures and the full builds load ZZ
-- groups of their own, which a 'ZZ%' read flagged as produced and not expected (KA2's first CI run).
-- Not a `fixture_only_tests` test: that var is ON in ci_full_build.py's full builds
-- (see assert_latest_estimate_hand_table).
{{ config(severity='error', enabled=var('fixture_tests', false)) }}

with expected as (
    select
        data_area_id as k_group,
        fiscal_year as k_year,
        fiscal_period as k_period,
        main_account as k_account,
        movement as k_movement,
        period_end as k_period_end,
        ytd as k_ytd,
        1 as sign
    from values(
        'data_area_id String, fiscal_year UInt16, fiscal_period UInt16, main_account String, movement Float64, period_end Float64, ytd Float64',
        ('ZZG1', 2025, 1, 'ZZ4000', -100, -100, -100),
        ('ZZG1', 2025, 2, 'ZZ4000', -30, -130, -130),
        ('ZZG1', 2025, 3, 'ZZ4000', 0, -130, -130),
        ('ZZG1', 2025, 13, 'ZZ4000', 130, 0, 0),
        ('ZZG1', 2026, 1, 'ZZ4000', -40, -40, -40),
        ('ZZG1', 2026, 2, 'ZZ4000', 0, -40, -40),
        ('ZZG1', 2026, 3, 'ZZ4000', 0, -40, -40),
        ('ZZG1', 2025, 1, 'ZZ1900', 800, 800, 800),
        ('ZZG1', 2025, 2, 'ZZ1900', 0, 800, 800),
        ('ZZG1', 2025, 3, 'ZZ1900', 0, 800, 800),
        ('ZZG1', 2025, 13, 'ZZ1900', 0, 800, 800),
        ('ZZG1', 2026, 1, 'ZZ1900', 0, 800, 0),
        ('ZZG1', 2026, 2, 'ZZ1900', 0, 800, 0),
        ('ZZG1', 2026, 3, 'ZZ1900', 0, 800, 0),
        ('ZZG1', 2025, 0, 'ZZ1000', 500, 500, 500),
        ('ZZG1', 2025, 1, 'ZZ1000', 10, 510, 510),
        ('ZZG1', 2025, 2, 'ZZ1000', 0, 510, 510),
        ('ZZG1', 2025, 3, 'ZZ1000', 0, 510, 510),
        ('ZZG1', 2025, 13, 'ZZ1000', 0, 510, 510),
        ('ZZG1', 2026, 1, 'ZZ1000', 0, 510, 0),
        ('ZZG1', 2026, 2, 'ZZ1000', 0, 510, 0),
        ('ZZG1', 2026, 3, 'ZZ1000', 7, 517, 7),
        ('ZZG2', 2025, 1, 'ZZ4000', -60, -60, -60),
        ('ZZG2', 2025, 2, 'ZZ4000', 0, -60, -60),
        ('ZZG2', 2025, 3, 'ZZ4000', 5, -55, -55),
        ('ZZG2', 2025, 1, 'ZZ1000', 300, 300, 300),
        ('ZZG2', 2025, 2, 'ZZ1000', 0, 300, 300),
        ('ZZG2', 2025, 3, 'ZZ1000', 0, 300, 300)
    )
    where 'ZZG1' in (select consolidation_group from {{ ref('gold_fully_consolidated_tb') }})
       or 'ZZG1' in (select data_area_id from {{ ref('gold_consolidated_fact') }})
),

expected_movement_basis as (
    select
        data_area_id as k_group,
        fiscal_year as k_year,
        fiscal_period as k_period,
        main_account as k_account,
        movement as k_movement,
        period_end as k_period_end,
        ytd as k_ytd,
        1 as sign
    from values(
        'data_area_id String, fiscal_year UInt16, fiscal_period UInt16, main_account String, movement Float64, period_end Float64, ytd Float64',
        ('ZZG3', 2025, 1, 'ZZ4000', -100, -100, -100),
        ('ZZG3', 2025, 2, 'ZZ4000', 0, -100, -100),
        ('ZZG3', 2025, 13, 'ZZ4000', 0, -100, -100),
        ('ZZG3', 2026, 1, 'ZZ4000', -40, -40, -40),
        ('ZZG3', 2025, 1, 'EQ_INCOME', -10, -10, -10),
        ('ZZG3', 2025, 2, 'EQ_INCOME', 0, -10, -10),
        ('ZZG3', 2025, 13, 'EQ_INCOME', 0, -10, -10),
        ('ZZG3', 2026, 1, 'EQ_INCOME', 0, 0, 0),
        ('ZZG3', 2025, 1, 'ZZ1000', 100, 100, 100),
        ('ZZG3', 2025, 2, 'ZZ1000', 0, 100, 100),
        ('ZZG3', 2025, 13, 'ZZ1000', 0, 100, 100),
        ('ZZG3', 2026, 1, 'ZZ1000', 0, 100, 0)
    )
    where 'ZZG3' in (select consolidation_group from {{ ref('gold_fully_consolidated_tb') }})
       or 'ZZG3' in (select data_area_id from {{ ref('gold_consolidated_fact') }})
),

produced as (
    select
        data_area_id as k_group,
        toUInt16(fiscal_year) as k_year,
        toUInt16(fiscal_period) as k_period,
        toString(main_account) as k_account,
        toFloat64(consolidated_amount) as k_movement,
        toFloat64(period_end_amount) as k_period_end,
        toFloat64(ytd_amount) as k_ytd,
        -1 as sign
    from {{ ref('gold_consolidated_fact') }}
    where data_area_id in ('ZZG1', 'ZZG2', 'ZZG3')
)

select k_group, k_year, k_period, k_account, k_movement, k_period_end, k_ytd, sum(sign) as net
from (
    select * from expected
    union all
    select * from expected_movement_basis
    union all
    select * from produced
)
group by k_group, k_year, k_period, k_account, k_movement, k_period_end, k_ytd
having net != 0
