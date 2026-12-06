"""konsol#657 review (MAJOR 1): the shared hierarchy-node tests stay in every
non-allocation build.

assert_hierarchy_node_columns and assert_hierarchy_node_period_declared read
the four node models of the reporting and scenarios domains. The allocated P&L
rollup (gold_cost_allocation_pnl_at_hierarchy_node) is domain:allocation, an
isolated scope: konsol's build_command.isolated_excludes adds
`--exclude tag:domain:allocation` to every other build, and the close checks
exclude it on a site with no approved run (assertion_run._not_applicable_checks).
dbt's indirect selection drops a test when any parent is excluded, so a shared
test that refs the allocation model vanishes from the reporting build, the full
build and the close checks. The allocation model has its own copies under
tests/cost_allocation/, listed in the allocation scope.

The text checks need nothing installed. The `dbt ls` checks (no connection)
run when dbt is on the host, as test_consolidation_core_exits_relation does.

`python -m unittest -v tests.test_hierarchy_node_tests_scope`
"""
import os
import re
import shutil
import subprocess
import unittest

PROJECT_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DBT_PROJECT = os.path.join(PROJECT_ROOT, "dbt_project")
TESTS = os.path.join(DBT_PROJECT, "tests")
ALLOCATION_MODEL = "gold_cost_allocation_pnl_at_hierarchy_node"
SHARED = {
    "assert_hierarchy_node_columns": os.path.join(TESTS, "assert_hierarchy_node_columns.sql"),
    "assert_hierarchy_node_period_declared": os.path.join(TESTS, "assert_hierarchy_node_period_declared.sql"),
}
COPIES = {
    "assert_cost_allocation_pnl_node_columns": os.path.join(
        TESTS, "cost_allocation", "assert_cost_allocation_pnl_node_columns.sql"),
    "assert_cost_allocation_pnl_node_period_declared": os.path.join(
        TESTS, "cost_allocation", "assert_cost_allocation_pnl_node_period_declared.sql"),
}
REF_RE = re.compile(r"ref\(\s*'([^']+)'\s*\)")


def read(path):
    with open(path, encoding="utf-8") as f:
        return f.read()


def refs(path):
    return set(REF_RE.findall(read(path)))


def find_dbt():
    candidates = [os.environ.get("KONSOLIDAT_DBT"),
                  os.path.join(PROJECT_ROOT, ".venv", "bin", "dbt"),
                  shutil.which("dbt")]
    for c in candidates:
        if c and os.path.exists(c):
            return c
    return None


def dbt_tests(dbt, *args):
    out = subprocess.run(
        [dbt, "ls", "--project-dir", DBT_PROJECT, "--profiles-dir", DBT_PROJECT,
         "--resource-type", "test", "--output", "name", "-q", *args],
        capture_output=True, text=True, timeout=900)
    if out.returncode != 0:
        raise AssertionError("dbt ls failed:\n" + out.stdout + out.stderr)
    return {line.strip() for line in out.stdout.splitlines() if line.strip()}


class SharedNodeTestsStayOutOfTheAllocationScope(unittest.TestCase):
    def test_shared_tests_ref_no_allocation_model(self):
        for name, path in SHARED.items():
            with self.subTest(test=name):
                self.assertNotIn(ALLOCATION_MODEL, refs(path),
                                 f"{name} refs the isolated allocation model and drops out of every other build")

    def test_allocation_copies_exist_and_ref_the_model(self):
        for name, path in COPIES.items():
            with self.subTest(test=name):
                self.assertTrue(os.path.isfile(path), f"{path} missing")
                self.assertIn(ALLOCATION_MODEL, refs(path))
                self.assertFalse(refs(path) & {"gold_tb_at_hierarchy_node", "gold_budget_at_hierarchy_node",
                                               "gold_variance_at_hierarchy_node",
                                               "gold_unassigned_hierarchy_members"},
                                 f"{name} must read only the allocation model, or it leaves the scope")


class DbtListsTheTestsWhereTheBuildsRun(unittest.TestCase):
    """What konsol's selectors actually select (build_command.py:
    reporting = `+tag:domain:reporting`, full = no selector, every non-allocation
    build adds `--exclude tag:domain:allocation`)."""

    @classmethod
    def setUpClass(cls):
        cls.dbt = find_dbt()
        if cls.dbt is None:
            raise unittest.SkipTest("dbt not installed (set KONSOLIDAT_DBT)")
        cls.reporting = dbt_tests(cls.dbt, "--select", "+tag:domain:reporting", "--exclude", "tag:domain:allocation")
        cls.full = dbt_tests(cls.dbt, "--exclude", "tag:domain:allocation")
        cls.allocation = dbt_tests(cls.dbt, "--select", "tag:domain:allocation")

    def test_shared_tests_are_in_the_reporting_build(self):
        self.assertTrue(set(SHARED) <= self.reporting, sorted(set(SHARED) - self.reporting))

    def test_shared_tests_are_in_the_full_build(self):
        self.assertTrue(set(SHARED) <= self.full, sorted(set(SHARED) - self.full))

    def test_allocation_copies_are_in_the_allocation_scope_only(self):
        self.assertTrue(set(COPIES) <= self.allocation, sorted(set(COPIES) - self.allocation))
        self.assertFalse(set(COPIES) & self.full, sorted(set(COPIES) & self.full))
        self.assertFalse(set(SHARED) & self.allocation, sorted(set(SHARED) & self.allocation))


if __name__ == "__main__":
    unittest.main()
