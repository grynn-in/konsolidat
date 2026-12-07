#!/usr/bin/env python3
"""The first dbt build on a fresh, trial-balance-only site (konsol#182).

A site that takes its figures from uploaded trial balances has no ERP rows and
no ERP exchange-rate quotes. Its warehouse is exactly what
a fresh ClickHouse volume gets: clickhouse/init-db.sql and
clickhouse/raw-schema.sql, every table empty. This script builds that shape
under a scratch prefix and runs

    dbt build --select @silver_main_accounts @gold_spread_budget

(the chart model, everything downstream of it, and all their ancestors; and the
same for the budget fact, see SELECTION), then
requires ERROR=0 and the literal `OK created` for silver_main_accounts and
gold_consolidated_trial_balance.

Nothing named epm_* is touched. The databases are <prefix>, <prefix>_staging,
<prefix>_gold, <prefix>_raw, ... ; a copy of the dbt project has every epm_*
schema rewritten to the prefix, and its own profiles.yml (schema: <prefix>), so
models land beside their sources exactly as they do on a real stack. The prefix
must not exist yet; everything it creates is dropped at the end (--keep to
inspect it).

--fixture also loads a small ZZ data set (a published chart, one entity, one
group, one claimed TB submission) and checks the same
selection still builds with rows in gold_consolidated_trial_balance. It then
plants one bad ERP quote in <prefix>_silver.silver_exchange_rates and requires
the ERP-quote tests to flag it, so a TB-only guard cannot hide a real problem.

Connection: CLICKHOUSE_HOST / CLICKHOUSE_PORT / CLICKHOUSE_USER /
CLICKHOUSE_PASSWORD (HTTP interface). Needs dbt-core + dbt-clickhouse, which
bring clickhouse-connect.

    python scripts/tb_only_first_build.py --prefix kab_fb [--fixture] [--dbt PATH]
"""

import argparse
import os
import re
import shutil
import subprocess
import sys
import tempfile

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LAYERS = ("staging", "gold", "raw", "bronze", "silver")
SCHEMA_RE = re.compile(r"\bepm_(?=(?:%s)\b)" % "|".join(LAYERS))
BARE_DB_RE = re.compile(r"\bepm(?=\s*;)")  # CREATE DATABASE IF NOT EXISTS epm;
MUST_CREATE = ("silver_main_accounts", "gold_consolidated_trial_balance")
ERP_QUOTE_TESTS = ("assert_exchange_rate_currencies_are_iso", "assert_exchange_rate_sane_magnitude")
# #191: cast_to_decimal128's regression test. The empty-site build already
# selects it (its `-- depends_on:` makes it reachable from @silver_main_accounts),
# but show() never names a passing test, so the log can't show it ran. Run it
# by name as a must-pass check, so a regression fails the job under its own name.
CAST_TEST = "assert_cast_to_decimal128_is_exact"

#: What the build selects. @silver_main_accounts already builds gold_spread_budget
#: (an ancestor of gold_scenario_trial_balance) but not the forecast read views
#: downstream of it (konsol#348 S6: gold_forecast_current and
#: gold_forecast_current_at_hierarchy_node), which no chart descendant reads. dbt's
#: eager indirect selection still picks the tests that tie those views to the fact
#: (one parent selected is enough), and on a fresh site they ERRORed on the missing
#: view. @gold_spread_budget builds the views, so the tests run against them; it adds
#: those two models and nothing else. A site's first build is a full build
#: (scripts/dbt-init.sh), which builds them anyway.
#: konsol#552 D3: assert_budget_exit_treatment_declared refs gold_budget_ownership_exits,
#: which no descendant or ancestor of the two nodes above reads, so eager indirect
#: selection ran the test against a relation that was never built (ERROR on a fresh site).
#: Naming the model builds it first; it adds that one model.
SELECTION = ("@silver_main_accounts", "@gold_spread_budget", "gold_budget_ownership_exits")


#: konsol#287: the budget input tables name no dimension in init-db.sql; konsol
#: adds the site's Published in_budget dimensions by ALTER. A fresh site built
#: here has no konsol, so these stand in for it.
BUDGET_INPUT_TABLES = ("epm_gold.budget_annual_input", "epm_raw.budget_entries")
DIM_NAME_RE = re.compile(r"dim_[a-z0-9_]+\Z")


#: konsol#287: konsolidat ships no dimensions (decided 17 Sep 2026), so
#: dbt_project.yml's default is empty and a site's own declaration is written
#: there by konsol. The test fixtures are not a site: they declare here the
#: dimensions their rows carry, and the builds that run them (ci_full_build.py's
#: first leg, fixture_gate.py) pass this with --vars. These are TEST data; the
#: names are the ones the fixtures were written against (konsol#287 S2 re-points
#: them to ZZ names).
FIXTURE_DIMENSIONS = [
    {"name": "dim_business_unit", "source_column": "dim_business_unit",
     "label": "Business Unit", "cube_type": "string", "in_budget": False},
    {"name": "dim_cost_center", "source_column": "dim_cost_center",
     "label": "Cost Center", "cube_type": "string", "in_budget": True},
    {"name": "dim_department", "source_column": "dim_department",
     "label": "Department", "cube_type": "string", "in_budget": True},
]


#: konsol#348 S4 (W3 review): a singular test that re-runs the consolidation
#: core (assert_consolidation_core_grain_extra_is_a_partition) is disabled by
#: default, `config(enabled=var('fixture_only_tests', false))`: on a site it cost
#: twice the model it guards, and an error in it skips the consolidated trial
#: balance's children. ci_full_build.py's two legs enable it (a full build has
#: no refuse path), and the gate enables it for a fixture that names such a
#: test and for no other: enabled on every gate call, it joined the build of a
#: `refuse` fixture, errored first, and dbt SKIPPED the model the fixture
#: expected REFUSED. dbt takes ONE --vars flag, so the var rides in the same
#: payload as the dimensions. tests/test_fixture_only_tests.py pins all of it.
FIXTURE_ONLY_TESTS = {"fixture_only_tests": True}
FIXTURE_ONLY_CONFIG = re.compile(
    r"\{\{\s*config\(\s*enabled\s*=\s*var\(\s*'fixture_only_tests'\s*,\s*false\s*\)\s*\)\s*\}\}")


#: konsolidat#432: a hand-table test (dbt_project/tests/*hand_table*.sql) builds its
#: expected rows from literals and is vacuous only where its fixture's codes are
#: absent, so on a live site whose test data reuses them it fails the build. Each
#: carries `config(enabled=var('fixture_tests', false))`; only the fixture gate
#: passes the var, in the same payload. It is not `fixture_only_tests`, which
#: ci_full_build.py enables on data without fixtures. tests/test_hand_table_fixture_only.py.
FIXTURE_TESTS = {"fixture_tests": True}


def fixture_only_tests():
    """The singular tests that carry the fixture-only config, by name."""
    tests_dir = os.path.join(REPO, "dbt_project", "tests")
    found = set()
    for root, _dirs, files in os.walk(tests_dir):
        for name in files:
            if name.endswith(".sql"):
                with open(os.path.join(root, name), encoding="utf-8") as f:
                    if FIXTURE_ONLY_CONFIG.search(f.read()):
                        found.add(name[:-4])
    return found


def fixture_dimension_vars(fixture_only=False, fixture_tests=False):
    """dbt arguments that build at the fixtures' declared dimensions; with
    fixture_only=True the fixture-only tests are enabled too, with
    fixture_tests=True the hand-table tests (konsolidat#432)."""
    import json

    return ["--vars", json.dumps({"dimensions": FIXTURE_DIMENSIONS, **(FIXTURE_ONLY_TESTS if fixture_only else {}),
                                         **(FIXTURE_TESTS if fixture_tests else {})})]


def zero_dimension_vars(fixture_only=False, fixture_tests=False):
    """dbt arguments for the zero-dimension leg (konsolidat#220's guard: a site
    that declares no dimension); with fixture_only=True the fixture-only tests
    are enabled too."""
    import json

    return ["--vars", json.dumps({"dimensions": [], **(FIXTURE_ONLY_TESTS if fixture_only else {}),
                                         **(FIXTURE_TESTS if fixture_tests else {})})]


def project_dimensions():
    """The `dimensions` var of dbt_project.yml: what the build will read."""
    import yaml  # dbt-core brings it; imported here so the module needs none

    with open(os.path.join(REPO, "dbt_project", "dbt_project.yml"), encoding="utf-8") as f:
        return (yaml.safe_load(f).get("vars") or {}).get("dimensions") or []


def budget_dimension_columns(dims, prefix="epm"):
    """The ALTERs konsol runs on a site declaring ``dims`` (the dimensions var).

    One ADD COLUMN per budget input table per dimension marked in_budget, the
    set gold_spread_budget reads through get_budget_dimensions(). Names are
    validated before they are interpolated, as konsol does.
    """
    names = [d["name"] for d in dims if d.get("in_budget")]
    bad = [n for n in names if not DIM_NAME_RE.match(n)]
    if bad:
        raise SystemExit(f"refusing budget dimension names {bad}: not dim_[a-z0-9_]+")
    return [rewrite(f"ALTER TABLE {t} ADD COLUMN IF NOT EXISTS {n} String DEFAULT ''", prefix)
            for t in BUDGET_INPUT_TABLES for n in names]


def rewrite(text, prefix):
    text = SCHEMA_RE.sub(prefix + "_", text)
    return BARE_DB_RE.sub(prefix, text)


def split_sql(text):
    """Statements separated by ';', ignoring -- comments and quoted text."""
    out, buf, i, quoted = [], [], 0, False
    while i < len(text):
        c = text[i]
        if quoted:
            buf.append(c)
            if c == "\\" and i + 1 < len(text):
                buf.append(text[i + 1])
                i += 1
            elif c == "'":
                quoted = False
        elif c == "'":
            quoted = True
            buf.append(c)
        elif text.startswith("--", i):
            while i < len(text) and text[i] != "\n":
                i += 1
            continue
        elif c == ";":
            out.append("".join(buf).strip())
            buf = []
        else:
            buf.append(c)
        i += 1
    out.append("".join(buf).strip())
    return [s for s in out if s]


def copy_project(prefix, dest):
    src = os.path.join(REPO, "dbt_project")
    shutil.copytree(src, dest, ignore=shutil.ignore_patterns("target", "logs", "dbt_packages", "* 2.*"))
    for root, _dirs, files in os.walk(dest):
        for name in files:
            if name.endswith((".sql", ".yml", ".yaml")):
                path = os.path.join(root, name)
                with open(path, encoding="utf-8") as f:
                    text = f.read()
                new = rewrite(text, prefix)
                if new != text:
                    with open(path, "w", encoding="utf-8") as f:
                        f.write(new)
    with open(os.path.join(dest, "profiles.yml"), "w", encoding="utf-8") as f:
        f.write(
            "open_epm:\n"
            "  target: scratch\n"
            "  outputs:\n"
            "    scratch:\n"
            "      type: clickhouse\n"
            "      host: \"{{ env_var('CLICKHOUSE_HOST', 'localhost') }}\"\n"
            "      port: \"{{ env_var('CLICKHOUSE_PORT', '8123') | int }}\"\n"
            "      user: \"{{ env_var('CLICKHOUSE_USER', 'default') }}\"\n"
            "      password: \"{{ env_var('CLICKHOUSE_PASSWORD', '') }}\"\n"
            "      schema: %s\n"
            "      secure: false\n"
            "      verify: false\n"
            "      connect_timeout: 30\n"
            "      send_receive_timeout: 300\n" % prefix
        )


def fixture_sql(p):
    chart_cols = (
        "main_account, account_name, chart_of_accounts, parent_account, is_group, account_type, "
        "statement_section, sub_section, normal_balance, time_balance, fx_method, is_posting, "
        "is_suspended, allow_ic, cf_category, cf_line_item, is_cash, main_account_category, status, "
        # konsolidat#199 (konsol row K7): the year-end close's account, one per chart
        "is_retained_earnings"
    )
    return [
        f"INSERT INTO {p}_staging.main_accounts ({chart_cols}) VALUES "
        "('ZZ', 'ZZ group chart', 'ZZCOA', '', 1, '', '', '', '', '', '', 0, 0, 0, '', '', 0, '', 'Published', 0), "
        "('ZZ1000', 'ZZ cash', 'ZZCOA', 'ZZ', 0, 'Asset', 'Balance Sheet', 'Current Assets', 'Debit', 'Balance', 'closing', 1, 0, 0, '', '', 1, 'CASH', 'Published', 0), "
        "('ZZ3000', 'ZZ share capital', 'ZZCOA', 'ZZ', 0, 'Equity', 'Balance Sheet', 'Equity', 'Credit', 'Balance', 'historical', 1, 0, 0, '', '', 0, 'EQUITY', 'Published', 0), "
        "('ZZ3100', 'ZZ retained earnings', 'ZZCOA', 'ZZ', 0, 'Equity', 'Balance Sheet', 'Equity', 'Credit', 'Balance', 'historical', 1, 0, 0, '', '', 0, 'EQUITY', 'Published', 1), "
        "('ZZ4000', 'ZZ revenue', 'ZZCOA', 'ZZ', 0, 'Revenue', 'Profit and Loss', 'Revenue', 'Credit', 'Period', 'average', 1, 0, 0, '', '', 0, 'REVENUE', 'Published', 0)",
        # every balance-sheet account is categorised for the cash flow
        # (the relationships test on gold_bs_movement.main_account)
        f"INSERT INTO {p}_staging.cash_flow_categories VALUES "
        "('ZZ1000', 'Operating', 'Cash', 1, 'Published'), "
        "('ZZ3000', 'Financing', 'Share capital', 0, 'Published'), "
        "('ZZ3100', 'Financing', 'Retained earnings', 0, 'Published')",
        f"INSERT INTO {p}_staging.entities VALUES ('ZZOP', 'ZZ Operating', 'ZZGRP', 0, 'Active', 'USD', 'US', '')",
        # konsolidat#199: the fiscal calendar for the ZZ batch's year (2026 P1) with its
        # Closing period, columns named (tests/test_fiscal_periods_ddl.py)
        f"INSERT INTO {p}_staging.fiscal_periods (fiscal_year, fiscal_period, period_code, period_label, period_type, start_date, end_date, quarter, status) VALUES (2026, 1, 'FY2026-P01', 'Jan 2026', 'Regular', '2026-01-01', '2026-01-31', 'Q1', 'Open'), (2026, 13, 'FY2026-P13', 'FY2026 closing', 'Closing', '2026-12-31', '2026-12-31', 'Q4', 'Open')",
        f"INSERT INTO {p}_gold.consolidation_groups (consolidation_group, data_area_id, entity_name, reporting_currency) VALUES "
        "('ZZGRP', '', 'ZZ Group', 'USD'), ('ZZGRP', 'ZZOP', 'ZZ Operating', 'USD')",
        f"INSERT INTO {p}_staging.consolidation_hierarchy (consolidation_group, data_area_id, parent_group, hierarchy_level, path) VALUES "
        "('ZZGRP', 'ZZOP', '', 1, 'ZZGRP')",
        # columns named (tests/test_ownership_graph_ddl.py): the graph columns default to ''
        f"INSERT INTO {p}_staging.consolidation_ancestry (consolidation_group, data_area_id, link_group, link_data_area_id, link_depth, depth, path, path_id, link_owner_group, link_owner_data_area_id) VALUES "
        "('ZZGRP', 'ZZOP', 'ZZGRP', 'ZZOP', 1, 1, 'ZZGRP/ZZOP', 'ZZGRP/ZZOP', 'ZZGRP', '')",
        # konsol#117 pair 1: a period is a link and names its owner; the macro
        # matches a closure link on the owned AND the owner node, so this row's
        # owner must be the ancestry row's link_owner_group above.
        f"INSERT INTO {p}_staging.ownership_periods (consolidation_group, data_area_id, effective_date, ownership_pct, consolidation_method, owner_group, owner_data_area_id) VALUES "
        "('ZZGRP', 'ZZOP', '2020-01-01', 100, 'full', 'ZZGRP', '')",
        f"INSERT INTO {p}_gold.currencies VALUES ('USD', 'US Dollar', '$', 2, 0)",
        # konsolidat#206: the scenarios a real site gets from konsol's Scenario
        # fixtures (synced to epm_gold.scenario_definitions); the GL branch of
        # gold_scenario_trial_balance stamps the one active actual scenario, and
        # assert_scenario_rows_declared fails rows under an undeclared id
        f"INSERT INTO {p}_gold.scenario_definitions (scenario_id, scenario_name, scenario_type, is_active) VALUES "
        "('ACTUAL', 'Actual', 'actual', 1), ('BUDGET', 'Budget', 'budget', 1), ('FORECAST', 'Forecast', 'forecast', 1)",
        # konsol#348 S4-Q7 (a): the one Rate Set flagged Is Actuals that a real
        # site gets from konsol's patch (ACTUAL). gold_consolidated_trial_balance
        # translates at that set's rates only, and its guard refuses a build
        # with zero or two flagged sets even when nothing is translated
        # (tests/test_rate_sets_ddl.py pins this row).
        f"INSERT INTO {p}_staging.rate_sets (rate_set, label, is_actuals) VALUES ('ACTUAL', 'Actual', 1)",
        f"INSERT INTO {p}_raw.trial_balance_submissions (batch_id, data_area_id, fiscal_year, fiscal_period, main_account, debit_amount, credit_amount, description, submission_name, submitted_at) VALUES "
        "('ZZB1', 'ZZOP', 2026, 1, 'ZZ1000', 150, 0, '', 'ZZ-TBS-1', now()), "
        "('ZZB1', 'ZZOP', 2026, 1, 'ZZ3000', 0, 50, '', 'ZZ-TBS-1', now()), "
        "('ZZB1', 'ZZOP', 2026, 1, 'ZZ4000', 0, 100, '', 'ZZ-TBS-1', now())",
        # konsolidat#199: columns named, basis declared (tests/test_raw_submission_ddl.py)
        f"INSERT INTO {p}_raw.trial_balance_submission_control (batch_id, submission_name, data_area_id, fiscal_year, fiscal_period, row_count, claimed_at, amount_basis) VALUES ('ZZB1', 'ZZ-TBS-1', 'ZZOP', 2026, 1, 3, now(), 'Period movement')",
    ]


def run_dbt(dbt, project, args, log_path):
    cmd = [dbt, "--no-use-colors"] + args + ["--project-dir", project, "--profiles-dir", project]
    print("$ " + " ".join(cmd), flush=True)
    proc = subprocess.run(cmd, cwd=project, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    with open(log_path, "w", encoding="utf-8") as f:
        f.write(proc.stdout)
    return proc.returncode, proc.stdout


def summary(out):
    """{'PASS': n, 'WARN': n, 'ERROR': n, ...} from dbt's `Done.` line."""
    m = re.search(r"Done\. ((?:[A-Z-]+=\d+ ?)+)", out)
    return {k: int(v) for k, v in re.findall(r"([A-Z-]+)=(\d+)", m.group(1))} if m else None


def created(out, prefix, model):
    """dbt-clickhouse prints `OK created sql table model `<schema>`.`<model>``."""
    return re.search(r"OK created .*`?%s_\w+`?\.`?%s\b" % (re.escape(prefix), model), out) is not None


def show(out):
    for line in out.splitlines():
        if re.search(r"\b(ERROR|FAIL|WARN)\b|OK created .*(%s)\b|Done\. PASS=" % "|".join(MUST_CREATE), line):
            print("    " + line.rstrip())


def build_selection(dbt, project, prefix, log_dir, label, extra=()):
    code, out = run_dbt(dbt, project, ["build", "--select", *SELECTION, *extra],
                        os.path.join(log_dir, f"{label}.log"))
    show(out)
    problems = []
    s = summary(out)
    if s is None:
        problems.append(f"{label}: no dbt summary line (exit {code})")
    elif s.get("ERROR"):
        problems.append(f"{label}: ERROR={s['ERROR']}")
    for model in MUST_CREATE:
        if not created(out, prefix, model):
            problems.append(f"{label}: no 'OK created' for {model}")
    return problems


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--prefix", required=True, help="scratch database prefix, e.g. kab_fb (never epm*)")
    ap.add_argument("--fixture", action="store_true", help="also build with ZZ data and probe the ERP-quote tests")
    ap.add_argument("--dbt", default="dbt", help="dbt executable")
    ap.add_argument("--keep", action="store_true", help="keep the scratch databases and project copy")
    a = ap.parse_args()

    if not re.fullmatch(r"[a-z][a-z0-9_]*", a.prefix) or a.prefix.startswith("epm"):
        sys.exit(f"refusing prefix {a.prefix!r}: lowercase identifier required, and never epm*")

    import clickhouse_connect

    client = clickhouse_connect.get_client(
        host=os.environ.get("CLICKHOUSE_HOST", "localhost"),
        port=int(os.environ.get("CLICKHOUSE_PORT", "8123")),
        username=os.environ.get("CLICKHOUSE_USER", "default"),
        password=os.environ.get("CLICKHOUSE_PASSWORD", ""),
    )
    ours = [a.prefix] + [f"{a.prefix}_{layer}" for layer in LAYERS]
    existing = sorted(
        r[0] for r in client.query(
            "select name from system.databases where name = {p:String} or startsWith(name, {pu:String})",
            parameters={"p": a.prefix, "pu": a.prefix + "_"},
        ).result_rows
    )
    if existing:
        sys.exit(f"refusing: databases already exist under this prefix (not a fresh site): {existing}")

    work = tempfile.mkdtemp(prefix=f"{a.prefix}_")
    project = os.path.join(work, "dbt_project")
    problems = []
    try:
        for name in ("init-db.sql", "raw-schema.sql"):
            with open(os.path.join(REPO, "clickhouse", name), encoding="utf-8") as f:
                for stmt in split_sql(rewrite(f.read(), a.prefix)):
                    if re.search(r"\bepm_", stmt):
                        raise SystemExit(f"unrewritten epm_ reference in {name}: {stmt[:120]}")
                    client.command(stmt)
        for stmt in budget_dimension_columns(project_dimensions(), a.prefix):
            client.command(stmt)
        copy_project(a.prefix, project)
        print(f"fresh TB-only shape created under {a.prefix}*; project copy at {project}")

        print("\n== empty site: dbt build --select " + " ".join(SELECTION))
        problems += build_selection(a.dbt, project, a.prefix, work, "empty")

        print(f"\n== {CAST_TEST}: must pass (a pure-literal test, needs no fixture)")
        code, out = run_dbt(a.dbt, project, ["test", "--select", CAST_TEST],
                            os.path.join(work, "cast_test.log"))
        show(out)
        s = summary(out)
        if s is None:
            problems.append(f"{CAST_TEST}: no dbt summary line (exit {code})")
        elif s.get("ERROR") or s.get("PASS", 0) < 1:
            problems.append(f"{CAST_TEST}: expected a clean PASS, got {s}")

        if a.fixture:
            for stmt in fixture_sql(a.prefix):
                client.command(stmt)
            print("\n== ZZ fixture: dbt build --select " + " ".join(SELECTION) + " --full-refresh")
            problems += build_selection(a.dbt, project, a.prefix, work, "fixture", ["--full-refresh"])
            counts = {
                t: client.command(f"select count() from {a.prefix}_{t} where data_area_id = 'ZZOP'" if t != "silver.silver_main_accounts"
                                  else f"select count() from {a.prefix}_{t} where startsWith(main_account_id, 'ZZ')")
                for t in ("silver.silver_main_accounts", "gold.gold_trial_balance", "gold.gold_consolidated_trial_balance")
            }
            print(f"    ZZ rows: {counts}")
            for t, n in counts.items():
                if not n:
                    problems.append(f"fixture: no ZZ rows in {t}")

            print("\n== ERP quotes present: one bad quote must be flagged")
            client.command(
                f"CREATE TABLE {a.prefix}_silver.silver_exchange_rates (from_currency String, to_currency String, "
                "valid_from Date, valid_to Date, exchange_rate Float64, exchange_rate_type String, recid Int64) "
                "ENGINE = MergeTree ORDER BY (from_currency, to_currency, valid_from)"
            )
            client.command(
                f"INSERT INTO {a.prefix}_silver.silver_exchange_rates VALUES "
                "('ZZX', 'USD', '2026-01-01', '2026-12-31', -1.0, 'Closing', 1)"
            )
            code, out = run_dbt(a.dbt, project, ["test", "--select"] + list(ERP_QUOTE_TESTS),
                                os.path.join(work, "erp_quotes.log"))
            show(out)
            expect = {"assert_exchange_rate_currencies_are_iso": "FAIL", "assert_exchange_rate_sane_magnitude": "WARN"}
            for test, status in expect.items():
                if not re.search(r"\b%s\b.*\b%s\b" % (status, test), out):
                    problems.append(f"erp quotes: expected {status} from {test}")
    finally:
        if a.keep:
            print(f"\nkept: databases {ours}, project {work}")
        else:
            for db in ours:
                client.command(f"DROP DATABASE IF EXISTS {db}")
            shutil.rmtree(work, ignore_errors=True)
            print(f"\ndropped {ours} and {work}")

    if problems:
        print("\nFAILED:\n  " + "\n  ".join(problems))
        return 1
    print("\nOK: TB-only first build is clean")
    return 0


if __name__ == "__main__":
    sys.exit(main())
