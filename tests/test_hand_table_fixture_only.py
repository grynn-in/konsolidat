"""konsolidat#432 option A: a hand-table test runs only in the fixture gate.

A hand-table test turns itself on with `'<code>' in (select ... from <staging
table>)`, so a live site whose test data reuses a fixture's codes (group ZZRG,
entity ZZRA) failed its build. Every dbt_project/tests/*hand_table*.sql is
therefore disabled by default, `config(enabled=var('fixture_tests', false))`, and
scripts/fixture_gate.py enables it in the one --vars payload of every dbt call it makes.
It is a var of its own, not `fixture_only_tests`: that one is ON in ci_full_build.py's
full builds, which have no fixture data, and a hand table run there fails (6 expected rows missing).

Plain unittest: `python -m unittest -v tests.test_hand_table_fixture_only`
"""
import glob
import importlib.util
import json
import os
import re
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TESTS_DIR = os.path.join(ROOT, "dbt_project", "tests")
FIXTURES = os.path.join(ROOT, "dbt_project", "test_fixtures")
CONFIG = re.compile(r"\{\{\s*config\([^)]*enabled\s*=\s*var\(\s*'fixture_tests'\s*,\s*false\s*\)[^)]*\)\s*\}\}")


def _gate():
    spec = importlib.util.spec_from_file_location("fixture_gate", os.path.join(ROOT, "scripts", "fixture_gate.py"))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def _read(p):
    with open(p, encoding="utf-8") as f:
        return f.read()


class HandTablesAreFixtureOnly(unittest.TestCase):
    def test_there_are_hand_table_tests(self):
        self.assertGreaterEqual(len(glob.glob(os.path.join(TESTS_DIR, "**", "*hand_table*.sql"), recursive=True)), 12)

    def test_every_hand_table_test_is_disabled_unless_the_var_is_set(self):
        missing = []
        for path in sorted(glob.glob(os.path.join(TESTS_DIR, "**", "*hand_table*.sql"), recursive=True)):
            sql = _read(path)
            m = CONFIG.search(sql)
            if not m:
                missing.append(os.path.basename(path))
        self.assertEqual(missing, [], "hand-table tests without config(enabled=var('fixture_tests', false))")

    def test_the_config_keeps_the_severity(self):
        for path in glob.glob(os.path.join(TESTS_DIR, "**", "*hand_table*.sql"), recursive=True):
            if "severity='error'" in _read(path) or 'severity="error"' in _read(path):
                self.assertEqual(len(re.findall(r"\bconfig\(", _read(path).split("\nwith ")[0].split("\nselect")[0])), 1,
                                 os.path.basename(path) + ": one merged config block")


def _payload(argv):
    assert argv.count("--vars") == 1, argv
    return json.loads(argv[argv.index("--vars") + 1])


class GateEnablesThem(unittest.TestCase):
    def test_every_gate_vars_payload_carries_fixture_tests(self):
        g = _gate()
        spec = {"name": "x", "expect": [("assert_something_else", "pass", 0)]}
        payloads = {
            "fixture_vars": _payload(g.fixture_vars(spec)),
            "fixture_vars zero": _payload(g.fixture_vars(spec, zero=True)),
            "DIM_VARS": _payload(g.DIM_VARS),
            "PARSE_VARS": _payload(g.PARSE_VARS),
        }
        for name, p in payloads.items():
            self.assertIs(p.get("fixture_tests"), True, name)
            self.assertIn("dimensions", p, name)

    def test_ci_full_build_does_not_enable_them(self):
        """A full build has no fixture data: a hand table run there is the failure #432 removes."""
        text = _read(os.path.join(ROOT, "scripts", "ci_full_build.py"))
        self.assertNotIn("fixture_tests", text)

    def test_a_fixture_naming_a_disabled_test_fails_loudly(self):
        """Without the var the test is not in dbt's results: judge() must fail the fixture, not pass it."""
        g = _gate()
        spec = {"name": "x", "expect": [("assert_disposal_hand_table", "pass", None)], "refuse": None}
        self.assertEqual(len(g.judge(spec, {"gold_x": ("model", "success", None, "")}, "")), 1)
        self.assertIn("did not run", g.judge(spec, {"gold_x": ("model", "success", None, "")}, "")[0])
        self.assertIn("nothing ran", g.judge(spec, {}, "")[0])

    def test_every_hand_table_test_is_named_by_some_fixture(self):
        """A test no fixture names would never run anywhere: the silent fallback this change must not create."""
        g = _gate()
        named = set()
        for path in glob.glob(os.path.join(FIXTURES, "*.sql")):
            for line in _read(path).splitlines():
                m = re.match(r"--\s*gate:\s*expect\s+(\w+)\s+(\w+)", line)
                if m and m.group(2) != "built":
                    named.add(m.group(1))
        tests = {os.path.basename(p)[:-4] for p in glob.glob(os.path.join(TESTS_DIR, "**", "*hand_table*.sql"), recursive=True)}
        self.assertEqual(sorted(tests - named), [])


if __name__ == "__main__":
    unittest.main()
