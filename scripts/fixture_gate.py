#!/usr/bin/env python3
"""The test_fixtures gate: prove a singular test can fail (konsolidat#266).

A fixture under dbt_project/test_fixtures/ seeds the rows one test is checked
against. `<name>.must_flag.sql` must make its test FAIL or WARN; any other
fixture must make it PASS. A test that cannot fail passes both, so the gate
catches it (konsolidat#249 and #238 were exactly that). Until #266 the script
that ran the fixtures lived in a maintainer's scratch checkout and no CI job
read the folder; decided by Deepak Pai, 11 Oct 2026, option G-1: commit the
gate and run every fixture in CI. Rejected: G-2, keep it manual.

Isolation. Nothing named epm_* is written. Per fixture the gate:

  1. drops and recreates the scratch databases zzg, zzg_raw, zzg_staging,
     zzg_bronze, zzg_silver, zzg_gold;
  2. creates, EMPTY and with the DDL of the matching epm_* table, every table
     the fixture file names (comments included, so a fixture names a model's
     other inputs in a comment to get them created), every declared dbt
     source, and in test mode every relation the selected tests read;
  3. runs the fixture with epm_ rewritten to zzg_ (ALTERs and CREATEs first,
     in file order, as written) and prints `fixture <table>: N rows`;
  4. runs dbt on a copy of the project whose epm_* schemas are rewritten to
     zzg_* (scripts/tb_only_first_build.py copy_project), reads
     target/run_results.json and judges the outcome;
  5. drops the scratch databases.

Where the DDL comes from. Live, the epm_* tables are the stack's own. In CI
there is no live stack, so `--prepare-ci` first builds one on the throwaway
ClickHouse: clickhouse/init-db.sql and raw-schema.sql (as ci_full_build.py
applies them), then `dbt run` of the whole project at the fixtures' declared
dimensions (FIXTURE_DIMENSIONS, tb_only_first_build.py; konsol#287: the shipped
default declares none, and every dbt call here passes the same declaration).
The DDL is taken from that build, not from clickhouse/*.sql alone, because
those files declare only the sources: every model table a fixture seeds
(gold_trial_balance, silver_entity_currencies, ...) exists only once dbt has
built it, and its columns are what the model's SQL makes them.

What a fixture declares. Optional `-- gate:` lines, anywhere in the file:

    -- gate: build <dbt selector ...>   run `dbt build --select <selector>`
                                        (default: `dbt test --select <tests>`)
    -- gate: expect <test> pass          judge this test (repeatable)
    -- gate: expect <test> flag <N>      it must FAIL or WARN with exactly N
                                        results (the count is required)
    -- gate: expect <test> flag <N> <column>=<value>
                                        as above, and all N rows carry that
                                        value in that column of the test's
                                        output (PR #424 re-review finding 2:
                                        a count alone passes when the same
                                        number of rows flags for the wrong
                                        reason, e.g. under another field)
    -- gate: expect <model> built       the model must build (a fixture whose
                                        rule is the model's own guard)
    -- gate: refuse <model> <text>      the build must ERROR on <model> with
                                        <text> in the log (a pre_hook guard)

With no `expect`, the test is the file name up to its first dot and it must
pass; a `.must_flag.` fixture always declares `expect <test> flag <N>`. A plain
fixture that declares `flag` is refused: the file name is the contract. So is a
line that looks like a directive and does not parse (`-- gate build`,
`-- Gate: build`). A fixture fails when dbt exits other than 0 or 1 (the
invocation failed and nothing ran), or when any table it inserts into ends
with 0 rows. In build mode
an ERROR on any model fails the fixture unless `refuse` names it.

Zero dimensions. The fixtures in ZERO_DIM_FIXTURES (budget and variance) run
a second time at `dimensions: []`, reported as `<name> [dimensions: []]`, so a
model that breaks for a site declaring none fails here too (konsol#287 review).

Usage:

    python scripts/fixture_gate.py <fixture.sql> [...]     # some fixtures
    python scripts/fixture_gate.py --all                   # every fixture
    python scripts/fixture_gate.py --all --prepare-ci      # CI: build first

`--prepare-ci` writes the epm_* databases, so it refuses to run unless the
warehouse is declared disposable (CI=true or --yes-destroy-this-warehouse),
as ci_full_build.py does.

Connection: CLICKHOUSE_HOST / PORT / USER / PASSWORD (HTTP interface).
"""

import argparse
import json
import os
import re
import shlex
import shutil
import subprocess
import sys
import tempfile

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(REPO, "scripts"))

from tb_only_first_build import (  # noqa: E402
    FIXTURE_DIMENSIONS, LAYERS, budget_dimension_columns, copy_project, fixture_dimension_vars, rewrite,
    fixture_only_tests, run_dbt, split_sql, zero_dimension_vars,
)

#: konsol#287: dbt_project.yml ships no dimension, so every dbt call here passes
#: the fixtures' own declaration (FIXTURE_DIMENSIONS in tb_only_first_build.py).
DIM_VARS = fixture_dimension_vars(fixture_tests=True)
#: konsol#287 review: every fixture runs at FIXTURE_DIMENSIONS, so a model that
#: breaks at zero dimensions (konsolidat#220's class: dim_select call sites that
#: leave a dangling comma or an empty CTE) would pass the gate. These budget and
#: variance fixtures run a second time at `dimensions: []`, a site that declares
#: none. Their budget rows name dim_cost_center / dim_department, but the fixture
#: ALTERs those columns onto the input table itself and every value the zero pass
#: relies on is the entity/account/period grain, so they run unchanged.
#: konsol#269 option E stage C: the allocated P&L fact renders one column per budget
#: dimension, so its built fixture runs again with none declared to show the view still
#: compiles and its test compares NULL with NULL. The group view (final stage) renders
#: the same per-dimension columns in its table, so its clean built fixture runs again too.
#: konsol#657 option A: the allocated P&L rollup to hierarchy nodes renders the same per-dimension
#: columns, so its built fixture runs again with none declared: the model still builds and its
#: tie-out test, which reads no dimension column, still passes.
ZERO_DIM_FIXTURES = ("variance_budget_scenario.sql", "variance_node_two_budgets.sql",
                     "assert_cost_allocation_pnl_fact_matches_table.sql",
                     "assert_cost_allocation_group_pnl_expected_values.sql",
                     "pnl_node_dimension_gated.sql")
#: konsol#348 S4 (W3 review): a fixture-only test (fixture_only_tests(), the
#: ones carrying config(enabled=var('fixture_only_tests', false))) is enabled
#: only for a fixture that names it, in an `expect` line or by its file name
#: (fixture_vars below). Enabled on every call, it joined the build of a
#: `refuse` fixture, errored on the data the model is meant to refuse, and dbt
#: SKIPPED the model the fixture expected REFUSED. The parse alone always
#: enables them, so the manifest knows such a test's parents when a fixture
#: needs them; a parse-time node is never run.
PARSE_VARS = fixture_dimension_vars(fixture_only=True, fixture_tests=True)

FIXTURES = os.path.join(REPO, "dbt_project", "test_fixtures")
TESTS = os.path.join(REPO, "dbt_project", "tests")
PREFIX = "zzg"
SCRATCH_DBS = [PREFIX] + [f"{PREFIX}_{layer}" for layer in LAYERS]
TABLE_RE = re.compile(r"\bepm_(%s)\.([A-Za-z0-9_]+)" % "|".join(LAYERS))
INSERT_RE = re.compile(r"^\s*INSERT\s+INTO\s+(zzg_\w+\.\w+)", re.I)
# Exactly `-- gate: <key> <args>`. Any other line that starts like one (`-- gate build`,
# `-- Gate: build`, `--gate:build`) is refused, never ignored: an ignored `build` line
# falls back to test mode and a plain fixture then passes on an empty table.
DIRECTIVE_RE = re.compile(r"^-- gate: (build|expect|refuse) (\S.*?)\s*$")
DIRECTIVE_LIKE_RE = re.compile(r"^--\s*gate\b", re.I)
#: `<column>=<value>` after a flag count: the column of the test's output the
#: flagged rows must carry the value in.
WHERE_RE = re.compile(r"^([A-Za-z_][A-Za-z0-9_]*)=(\S+)$")
#: dbt exits 1 when a node fails and 2 when the invocation itself is wrong (a bad
#: selector or flag). Only 0 and 1 mean the selected nodes ran.
DBT_RAN = (0, 1)
FLAGGED = ("fail", "warn")
LEAK_RE = re.compile(r"\bepm_(%s)\b|['\"]epm_?['\"]" % "|".join(LAYERS))


# ── the fixture's contract ──────────────────────────────────────────────────

def spec(path):
    """What the fixture asks for: mode, selector, expectations."""
    name = os.path.basename(path)
    with open(path, encoding="utf-8") as f:
        text = f.read()
    must_flag = ".must_flag." in name
    s = {"name": name, "text": text, "mode": "test", "selector": None,
         "expect": [], "refuse": None, "must_flag": must_flag, "where": {}}
    directives = []
    for line in text.splitlines():
        if DIRECTIVE_LIKE_RE.match(line):
            m = DIRECTIVE_RE.match(line)
            if not m:
                raise SystemExit(f"{name}: malformed gate directive {line!r}; "
                                 "write `-- gate: build|expect|refuse <args>`")
            directives.append(m.groups())
    for key, arg in directives:
        if key == "build":
            s["mode"], s["selector"] = "build", shlex.split(arg)
        elif key == "expect":
            parts = arg.split()
            if len(parts) not in (2, 3, 4) or parts[1] not in ("pass", "flag", "built"):
                raise SystemExit(f"{name}: bad directive `gate: expect {arg}`")
            if len(parts) == 4:
                m = WHERE_RE.match(parts[3])
                if parts[1] != "flag" or not m:
                    raise SystemExit(f"{name}: bad directive `gate: expect {arg}`; "
                                     "write `expect <test> flag <N> <column>=<value>`")
                if parts[0] in s["where"]:
                    # One filter per test: a second used to overwrite the first silently (round 3, finding 3 b).
                    raise SystemExit(f"{name}: a second `<column>=<value>` for {parts[0]}; "
                                     "one test takes one filter")
                s["where"][parts[0]] = m.groups()
            s["expect"].append((parts[0], parts[1], int(parts[2]) if len(parts) >= 3 else None))
        elif key == "refuse":
            model, _, needle = arg.partition(" ")
            s["refuse"] = (model, needle.strip().strip('"'))
    if not s["expect"] and not s["refuse"]:
        test = name.split(".")[0]
        s["expect"] = [(test, "flag" if must_flag else "pass", None)]
    for test, verdict, _n in s["expect"]:
        if verdict != "built" and not any(
                test + ".sql" in files for _d, _dirs, files in os.walk(TESTS)):
            raise SystemExit(f"{name}: no singular test {test} in dbt_project/tests")
    if (s["refuse"] or any(v == "built" for _t, v, _n in s["expect"])) and s["mode"] != "build":
        raise SystemExit(f"{name}: `built` and `refuse` need a `gate: build` selector")
    # The file name is the contract: a plain fixture never expects a flag, and a
    # must_flag fixture must expect one (or a refused build).
    flags = [t for t, v, _ in s["expect"] if v == "flag"]
    if not must_flag and (flags or s["refuse"]):
        raise SystemExit(f"{name}: a plain fixture must PASS; rename it .must_flag. to expect {flags or 'a refusal'}")
    if must_flag and not (flags or s["refuse"]):
        raise SystemExit(f"{name}: a .must_flag. fixture expects nothing to flag")
    # A flag without a count passes on any non-zero result, including the wrong rows.
    uncounted = [t for t, v, n in s["expect"] if v == "flag" and n is None]
    if uncounted:
        raise SystemExit(f"{name}: say how many rows {uncounted} must flag: `-- gate: expect <test> flag <N>`")
    return s


# ── scratch warehouse ───────────────────────────────────────────────────────

def client_from_env():
    import clickhouse_connect

    return clickhouse_connect.get_client(
        host=os.environ.get("CLICKHOUSE_HOST", "localhost"),
        port=int(os.environ.get("CLICKHOUSE_PORT", "8123")),
        username=os.environ.get("CLICKHOUSE_USER", "default"),
        password=os.environ.get("CLICKHOUSE_PASSWORD", ""),
    )


def reset_scratch(client, create=True):
    for db in SCRATCH_DBS:
        client.command(f"DROP DATABASE IF EXISTS {db}")
    if create:
        for db in SCRATCH_DBS:
            client.command(f"CREATE DATABASE {db}")


def epm_tables(client):
    """{'epm_gold.gold_trial_balance': engine} for every table the stack has."""
    rows = client.query(
        "select database, name, engine from system.tables where match(database, '^epm_(%s)$')"
        % "|".join(LAYERS)).result_rows
    return {f"{d}.{n}": e for d, n, e in rows}


INIT_DB = os.path.join(REPO, "clickhouse", "init-db.sql")
CREATE_RE = re.compile(r"\s*CREATE TABLE IF NOT EXISTS (epm_(?:%s)\.[A-Za-z0-9_]+)" % "|".join(LAYERS))


def init_db_tables():
    """{'epm_raw.budget_entries': CREATE statement} for every table init-db.sql declares."""
    with open(INIT_DB, encoding="utf-8") as f:
        stmts = split_sql(f.read())
    return {m.group(1): s for s in stmts if (m := CREATE_RE.match(s))}


def missing_table_statements(wanted, have, prefix):
    """CREATE statements, as <prefix>_*, for wanted tables init-db.sql declares and the stack lacks.

    A stack older than init-db.sql (konsol's budget_entries, say) has no table to
    clone; the one definition is init-db.sql, so fixtures do not carry a copy."""
    ddl = init_db_tables()
    return [rewrite(ddl[n], prefix) for n in sorted(wanted) if n not in have and n in ddl]


def scratch_dimension_columns(scratch_tables):
    """The fixtures' budget dimension columns, for the budget tables present in the scratch schema.

    Reuses tb_only_first_build.budget_dimension_columns (what konsol ALTERs on a site)."""
    return [s for s in budget_dimension_columns(FIXTURE_DIMENSIONS, PREFIX)
            if any(s.startswith(f"ALTER TABLE {t} ") for t in scratch_tables)]


SEED_TABLE_RE = re.compile(r"^\s*(?:INSERT\s+INTO|ALTER\s+TABLE)\s+(zzg_\w+\.\w+)", re.I)
MISSING_TABLE_RE = re.compile(r"Could not find table|UNKNOWN_TABLE|Code: 60\b|doesn't exist|does not exist", re.I)


def seed_problem(stmt, error):
    """Why a seed statement failed, as the fixture's verdict (konsol#348 S4b live test).

    A fixture that seeds a MODEL table (a .must_flag over gold_fully_consolidated_budget,
    say) presupposes the stack has built that model: the gate clones every table it
    names from the live epm_* DDL, and a model never built has no DDL to clone (only
    init-db.sql tables are created from text, missing_table_statements). Until now the
    ClickHouse error escaped run_fixture, the fixture got no verdict and the rest of
    the run was lost. Pure, so tests/test_fixture_gate_seed_errors.py can pin it."""
    first = (error or "").strip().splitlines()
    first = next((l.strip() for l in first if "DB::Exception" in l), first[0].strip() if first else "")
    m = SEED_TABLE_RE.match(stmt)
    table = m.group(1) if m else None
    if table and MISSING_TABLE_RE.search(error or ""):
        epm = table.replace(PREFIX + "_", "epm_", 1)
        return (f"seeds {table}, which does not exist on this stack ({epm} is not built, and it is not "
                f"an init-db.sql table the gate can create): build the model first, or seed its inputs "
                f"and build it with `-- gate: build`. ClickHouse: {first}")
    return f"seed statement refused: {stmt.strip().splitlines()[0][:120]} ... ClickHouse: {first}"


def clone_empty(client, epm_name, engine):
    zzg_name = rewrite(epm_name, PREFIX)
    if engine in ("View", "MaterializedView"):
        # A view's structure, as a table: the scratch copy holds no query.
        client.command(f"CREATE TABLE IF NOT EXISTS {zzg_name} ENGINE = MergeTree ORDER BY tuple() "
                       f"AS SELECT * FROM {epm_name} LIMIT 0")
    else:
        client.command(f"CREATE TABLE IF NOT EXISTS {zzg_name} AS {epm_name}")


def manifest_relations(manifest):
    """{unique_id: 'epm_<layer>.<table>'} for every model and source."""
    out = {}
    for uid, node in list(manifest["nodes"].items()) + list(manifest["sources"].items()):
        if node.get("resource_type") not in ("model", "source"):
            continue
        schema = node.get("schema") or ""
        database = node.get("database") or ""
        db = schema if schema.startswith(PREFIX) else database
        ident = node.get("identifier") or node.get("alias") or node["name"]
        if re.fullmatch(r"%s_(%s)" % (PREFIX, "|".join(LAYERS)), db or ""):
            out[uid] = "epm_" + db[len(PREFIX) + 1:] + "." + ident
    return out


def test_parents(manifest, tests):
    parents = set()
    for uid, node in manifest["nodes"].items():
        if node.get("resource_type") == "test" and node["name"] in tests:
            parents.update(node["depends_on"]["nodes"])
    return parents


# ── one fixture ─────────────────────────────────────────────────────────────

def fixture_vars(s, zero=False):
    """The one --vars payload for this fixture: its dimensions, plus
    fixture_only_tests only when the fixture names a fixture-only test, and
    fixture_tests always (konsolidat#432: the hand-table tests run here only)."""
    named = {t for t, v, _n in s["expect"] if v != "built"}
    needs = bool(named & fixture_only_tests())
    if zero:
        return zero_dimension_vars(fixture_only=needs, fixture_tests=True)
    return fixture_dimension_vars(fixture_only=needs, fixture_tests=True)


def passes(specs):
    """(spec, dim_vars, label) for each run: every fixture at FIXTURE_DIMENSIONS,
    then each ZERO_DIM_FIXTURES one again at `dimensions: []`."""
    plan = [(s, fixture_vars(s), s["name"]) for s in specs]
    plan += [(s, fixture_vars(s, zero=True), s["name"] + " [dimensions: []]")
             for s in specs if s["name"] in ZERO_DIM_FIXTURES]
    return plan


def run_fixture(client, dbt, project, manifest, tables, s, log_dir, dim_vars=DIM_VARS, label=None):
    label = label or s["name"]
    print(f"\n== {label}", flush=True)
    reset_scratch(client)
    relations = manifest_relations(manifest)
    wanted = {f"epm_{layer}.{t}" for layer, t in TABLE_RE.findall(s["text"])}
    wanted |= {rel for uid, rel in relations.items() if uid.startswith("source.")}
    tests = [t for t, v, _n in s["expect"] if v != "built"]
    if s["mode"] == "test":
        wanted |= {relations[uid] for uid in test_parents(manifest, tests) if uid in relations}
    for name in sorted(wanted):
        if name in tables:
            clone_empty(client, name, tables[name])
    for stmt in missing_table_statements(wanted, tables, PREFIX):
        client.command(stmt)
    present = {rewrite(n, PREFIX) for n in wanted if n in tables or n in init_db_tables()}
    for stmt in scratch_dimension_columns(present):
        client.command(stmt)

    loaded = []
    for stmt in split_sql(rewrite(s["text"], PREFIX)):
        if re.search(r"\bepm_", stmt):
            raise SystemExit(f"{s['name']}: unrewritten epm_ reference: {stmt[:120]}")
        try:
            client.command(stmt)
        except Exception as e:  # clickhouse_connect raises its own DatabaseError
            # This fixture fails with the reason; the run goes on to the next one.
            problem = seed_problem(stmt, str(e))
            reset_scratch(client, create=False)
            print(f"    PROBLEM: {problem}", flush=True)
            return "failed", [problem]
        m = INSERT_RE.match(stmt)
        if m and m.group(1) not in loaded:
            loaded.append(m.group(1))
    empty = []
    for t in loaded:
        n = client.command(f"select count() from {t}")
        print(f"    fixture {t}: {n} rows", flush=True)
        if not n:
            empty.append(t)
    # A fixture that loads nothing proves nothing: a plain one passes on an empty
    # table, and a test that cannot fail passes with it.
    if not loaded or empty:
        problem = (f"loaded 0 rows into {', '.join(empty)}" if empty
                   else "has no INSERT: it loads no rows")
        reset_scratch(client, create=False)
        print(f"    PROBLEM: {problem}", flush=True)
        return "failed", [problem]

    if s["mode"] == "build":
        # cautious: a test runs only when ALL its parents are selected, so the
        # build does not drag in a test whose other inputs this fixture never
        # created. The fixture's own tests are named, so they always run.
        args = ["build", "--indirect-selection", "cautious", "--select"] + s["selector"] + dim_vars
    else:
        args = ["test", "--select"] + tests + dim_vars
    log = os.path.join(log_dir, label.replace(" [dimensions: []]", ".zero-dims") + ".log")
    # The previous fixture's results must not be read as this one's: dbt leaves
    # run_results.json alone when the invocation fails before running anything.
    stale = os.path.join(project, "target", "run_results.json")
    if os.path.exists(stale):
        os.remove(stale)
    code, out = run_dbt(dbt, project, args, log)
    results = load_results(project) if code in DBT_RAN else {}
    for line in out.splitlines():
        if re.search(r"\b(PASS|FAIL|WARN|ERROR|SKIP)\b.*\b(assert_|gold_|silver_|bronze_)|Got \d+ result", line):
            print("    " + line.strip(), flush=True)
    problems = judge(s, results, out) if code in DBT_RAN else [
        f"dbt exited {code}: the invocation failed before anything ran (bad selector or flag?); "
        f"see {log}"]
    if code in DBT_RAN and s["where"]:
        # Before the reset: the compiled test reads the scratch tables.
        problems += where_problems(s, results, load_compiled(project),
                                   lambda sql, col, val: count_where(client, sql, col, val))
    reset_scratch(client, create=False)
    for p in problems:
        print(f"    PROBLEM: {p}", flush=True)
    return ("ok" if not problems else "failed"), problems


def load_results(project):
    path = os.path.join(project, "target", "run_results.json")
    if not os.path.exists(path):
        return {}
    with open(path, encoding="utf-8") as f:
        data = json.load(f)
    out = {}
    for r in data.get("results", []):
        name = r["unique_id"].split(".")[-1] if r["unique_id"].startswith("test.") else r["unique_id"].split(".")[2]
        out[name] = (r["unique_id"].split(".")[0], r["status"], r.get("failures"), r.get("message") or "")
    return out


def load_compiled(project):
    """{test name: compiled SQL} from run_results.json, for the column checks."""
    path = os.path.join(project, "target", "run_results.json")
    if not os.path.exists(path):
        return {}
    with open(path, encoding="utf-8") as f:
        data = json.load(f)
    return {r["unique_id"].split(".")[-1]: r.get("compiled_code") or ""
            for r in data.get("results", []) if r["unique_id"].startswith("test.")}


def count_where(client, sql, column, value):
    """Rows of the compiled test whose column holds value. The newline before
    the bracket closes a trailing `--` comment of the compiled SQL."""
    return int(client.query(f"select count() from (\n{sql}\n) where toString({column}) = {{v:String}}",
                            parameters={"v": value}).result_rows[0][0])


def where_problems(s, results, compiled, count_rows):
    """`expect <test> flag <N> <column>=<value>`: all N flagged rows carry the
    value. Only judged where the test flagged N (judge reports the rest)."""
    problems = []
    for test, (column, value) in s["where"].items():
        n = next(n for t, v, n in s["expect"] if t == test and v == "flag")
        got = results.get(test)
        if not got or got[1] not in FLAGGED or got[2] != n:
            continue
        sql = compiled.get(test)
        if not sql:
            problems.append(f"{test}: no compiled SQL in run_results.json to check {column}={value}")
            continue
        try:
            hits = count_rows(sql, column, value)
        except Exception as e:  # e.g. the test returns no such column: this fixture fails, the shard goes on
            first = str(e).strip().splitlines()[0][:200] if str(e).strip() else type(e).__name__
            problems.append(f"{test}: could not count {column}={value} in its output: {first}")
            continue
        if hits != n:
            problems.append(f"{test} must flag exactly {n} with {column}={value}, got {hits} of {got[2]}")
    return problems


def judge(s, results, out):
    problems = []
    if not results:
        return ["dbt wrote no run_results.json: nothing ran"]
    for test, verdict, n in s["expect"]:
        got = results.get(test)
        if got is None:
            problems.append(f"{test} did not run (not selected, or the build stopped before it)")
            continue
        _kind, status, failures, _msg = got
        if verdict == "built" and status != "success":
            problems.append(f"{test} must build, got {status.upper()}")
        if verdict == "pass" and status != "pass":
            problems.append(f"{test} must PASS, got {status.upper()} {failures or ''}".rstrip())
        if verdict == "flag":
            if status not in FLAGGED:
                problems.append(f"{test} must FAIL or WARN, got {status.upper()} — a test that cannot fail")
            elif n is not None and failures != n:
                problems.append(f"{test} must flag exactly {n}, got {failures}")
    model_errors = {name: msg for name, (kind, status, _f, msg) in results.items()
                    if kind == "model" and status == "error"}
    if s["refuse"]:
        model, needle = s["refuse"]
        if model not in model_errors:
            problems.append(f"{model} must be REFUSED (ERROR), got "
                            f"{results.get(model, ('', 'not run'))[1].upper()}")
        elif needle and needle not in out and needle not in model_errors[model]:
            problems.append(f"{model} errored, but not with {needle!r}")
        model_errors.pop(model, None)
    for model, msg in model_errors.items():
        problems.append(f"model {model} ERROR: {msg.splitlines()[0][:200] if msg else ''}")
    for name, (kind, status, _f, msg) in results.items():
        if status == "error" and kind == "test":
            problems.append(f"test {name} ERROR: {msg.splitlines()[0][:200] if msg else ''}")
    return problems


# ── CI: a stack to take the DDL from ────────────────────────────────────────

def prepare_ci(client, dbt, log_dir):
    """The epm_* shape a deployed stack has: sources from clickhouse/*.sql,
    models from a full `dbt run` at the fixtures' declared dimensions."""
    from ci_full_build import PROJECT, apply_schema

    apply_schema(client)
    code, out = run_dbt(dbt, PROJECT, ["run", *DIM_VARS], os.path.join(log_dir, "prepare-run.log"))
    m = re.search(r"Done\. .*", out)
    print("    " + (m.group(0) if m else f"no dbt summary (exit {code})"), flush=True)
    if code != 0:
        sys.exit(f"--prepare-ci: dbt run failed (exit {code}); see {log_dir}/prepare-run.log")


def parse_shard(text):
    """'K/N' -> (K, N), 1 <= K <= N. Anything else raises ValueError."""
    parts = text.split("/")
    if len(parts) != 2 or not all(x.isdigit() for x in parts):
        raise ValueError(f"--shard wants K/N with whole numbers (e.g. 2/3), got {text!r}")
    k, n = int(parts[0]), int(parts[1])
    if not 1 <= k <= n:
        raise ValueError(f"--shard K/N needs 1 <= K <= N, got {text!r}")
    return k, n


def select_shard(paths, k, n):
    """Shard k of n (1-based): sort by path, keep every file whose 0-based index i has i % n == k-1."""
    return [p for i, p in enumerate(sorted(paths)) if i % n == k - 1]


#: Each run writes this file into its --log-dir; --check-shards reads them back.
REPORT = "fixture-gate-ran.json"
ZERO_DIM_SUFFIX = " [dimensions: []]"


def expected_labels(names):
    """The run labels for these fixture file names, as passes() makes them."""
    return list(names) + [n + ZERO_DIM_SUFFIX for n in names if n in ZERO_DIM_FIXTURES]


def write_report(log_dir, shard, labels):
    with open(os.path.join(log_dir, REPORT), "w", encoding="utf-8") as f:
        json.dump({"shard": list(shard), "labels": list(labels)}, f, indent=1)


def read_reports(root):
    found = []
    for dirpath, _dirs, files in os.walk(root):
        if REPORT in files:
            with open(os.path.join(dirpath, REPORT), encoding="utf-8") as f:
                found.append(json.load(f))
    return found


def check_shards(reports, names):
    """konsolidat#370 B (Deepak Pai, 18 Nov 2026): the shards together ran every
    fixture exactly once. Returns the problems; empty means complete."""
    if not reports:
        return ["no shard wrote a report: no fixture is known to have run"]
    problems = []
    ns = {r["shard"][1] for r in reports}
    if len(ns) != 1:
        return [f"the shards disagree on N: {sorted(ns)}"]
    n = ns.pop()
    seen = sorted(r["shard"][0] for r in reports)
    for k in range(1, n + 1):
        if seen.count(k) != 1:
            problems.append(f"shard {k}/{n} reported {seen.count(k)} times, want once")
    counts = {}
    for r in reports:
        for label in r["labels"]:
            counts[label] = counts.get(label, 0) + 1
    want = expected_labels(sorted(names))
    for label in want:
        if label not in counts:
            problems.append(f"{label}: never ran")
        elif counts[label] > 1:
            problems.append(f"{label}: ran more than once ({counts[label]})")
    for label in sorted(set(counts) - set(want)):
        problems.append(f"{label}: ran, but is not a fixture file")
    return problems


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("fixtures", nargs="*", help="fixture files (default with --all: every one)")
    ap.add_argument("--all", action="store_true", help="run every fixture in dbt_project/test_fixtures")
    ap.add_argument("--dbt", default="dbt", help="dbt executable")
    ap.add_argument("--prepare-ci", action="store_true",
                    help="first build the epm_* shape on this (throwaway) ClickHouse")
    ap.add_argument("--yes-destroy-this-warehouse", action="store_true",
                    help="confirm the target ClickHouse is disposable (for --prepare-ci)")
    ap.add_argument("--log-dir", default=None, help="where to write the dbt logs")
    ap.add_argument("--shard", default=None, metavar="K/N",
                    help="run only shard K of N (1-based) of the selected fixtures, split by sorted path")
    ap.add_argument("--check-shards", default=None, metavar="DIR",
                    help="run nothing: fail unless the reports under DIR cover every fixture exactly once")
    a = ap.parse_args()

    if a.check_shards:
        names = sorted(f for f in os.listdir(FIXTURES) if f.endswith(".sql"))
        reports = read_reports(a.check_shards)
        problems = check_shards(reports, names)
        print(f"== shards: {len(reports)} report(s), {len(names)} fixture files, "
              f"{len(expected_labels(names))} runs expected")
        for p in problems:
            print(f"    PROBLEM: {p}")
        if problems:
            sys.exit(f"FAILED: the shards did not run every fixture exactly once ({len(problems)} problem(s))")
        print("every fixture ran exactly once")
        return

    paths = sorted(os.path.join(FIXTURES, f) for f in os.listdir(FIXTURES) if f.endswith(".sql")) \
        if a.all else [os.path.abspath(p) for p in a.fixtures]
    if not paths:
        sys.exit("no fixtures: name some, or pass --all")
    if a.shard:
        try:
            k, n = parse_shard(a.shard)
        except ValueError as e:
            sys.exit(str(e))
        total = len(paths)
        paths = select_shard(paths, k, n)
        print(f"== shard {k}/{n}: {len(paths)} of {total} fixtures", flush=True)
        if not paths:
            sys.exit(f"shard {k}/{n} has no fixtures")
    specs = [spec(p) for p in paths]  # every contract is checked before anything runs

    log_dir = a.log_dir or os.path.join(REPO, "ci-logs", "fixtures")
    os.makedirs(log_dir, exist_ok=True)
    client = client_from_env()

    if a.prepare_ci:
        if not (a.yes_destroy_this_warehouse or os.environ.get("CI") == "true"):
            sys.exit("refusing --prepare-ci: it writes the epm_* databases. Run it only against a "
                     "throwaway warehouse (CI=true, or --yes-destroy-this-warehouse).")
        print("== prepare: clickhouse/*.sql, then dbt run (the DDL the fixtures are cloned from)", flush=True)
        prepare_ci(client, a.dbt, log_dir)

    tables = epm_tables(client)
    if not tables:
        sys.exit("no epm_* tables here: nothing to take the DDL from (CI: pass --prepare-ci)")

    work = tempfile.mkdtemp(prefix="fixture_gate_")
    project = os.path.join(work, "dbt_project")
    copy_project(PREFIX, project)
    leaks = []
    for root, _d, files in os.walk(project):
        for fn in files:
            if fn.endswith((".sql", ".yml", ".yaml")) and "test_fixtures" not in root:
                with open(os.path.join(root, fn), encoding="utf-8") as f:
                    # A schema the rewrite missed: a qualified epm_<layer> name, or one
                    # assembled from a literal ('epm_' ~ layer, 'epm' ~ ...).
                    if LEAK_RE.search(f.read()):
                        leaks.append(os.path.join(root, fn))
    if leaks:
        sys.exit(f"refusing: the project copy still names epm_ in {leaks[:5]}")
    reset_scratch(client)
    code, out = run_dbt(a.dbt, project, ["parse", *PARSE_VARS], os.path.join(log_dir, "parse.log"))
    if code != 0:
        sys.exit(f"dbt parse failed (exit {code}); see {log_dir}/parse.log")
    with open(os.path.join(project, "target", "manifest.json"), encoding="utf-8") as f:
        manifest = json.load(f)

    verdicts = []
    try:
        for s, dim_vars, label in passes(specs):
            verdict, problems = run_fixture(client, a.dbt, project, manifest, tables, s, log_dir,
                                            dim_vars, label)
            verdicts.append((label, verdict, problems))
    finally:
        reset_scratch(client, create=False)
        shutil.rmtree(work, ignore_errors=True)

    write_report(log_dir, (k, n) if a.shard else (1, 1), [v[0] for v in verdicts])
    print("\n== fixtures")
    for name, verdict, problems in verdicts:
        print(f"    {verdict.upper():8} {name}" + (f"  — {problems[0]}" if problems else ""))
    failed = [v for v in verdicts if v[1] == "failed"]
    ok = sum(1 for v in verdicts if v[1] == "ok")
    print(f"\nfixtures: {ok} ok, {len(failed)} failed, {len(verdicts)} total")
    if failed:
        sys.exit(f"FAILED: {len(failed)} fixture(s) did not behave; logs in {log_dir}")


if __name__ == "__main__":
    main()
