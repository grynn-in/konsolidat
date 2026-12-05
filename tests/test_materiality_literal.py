"""The materiality floor has one definition and is resolved per group (konsolidat#209).

Policy (Deepak Pai, 18 Sep 2026): the floor is the Consolidation Group root's declared
`materiality_floor`, or half the smallest unit of its reporting currency. Mechanism
(Deepak Pai, 27 Nov 2026, option B): resolved per group in SQL by
`materiality_floor(group_expr)` in macros/materiality.sql, recorded by
gold_materiality_floor. This test keeps every other model, macro and test honest:

* the literal 0.005 (the old constant, and the two-decimal default) appears nowhere
  but the macro file's commentary;
* every call names the group (or, for an amount in another currency, the currency):
  the argument-less `materiality_floor()` that returned the constant is gone;
* the inspection model and its refusing test exist.

Plain unittest, no third-party imports, so CI runs it with
`python -m unittest -v tests.test_materiality_literal` (.github/workflows/dbt-checks.yml).
"""
import os
import re
import unittest

PROJECT_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DBT = os.path.join(PROJECT_ROOT, "dbt_project")
MACROS = os.path.join(DBT, "macros", "materiality.sql")
LITERAL = "0.005"
ALLOWED_LITERAL = {MACROS}
BARE_CALL = re.compile(r"(?<![\w.])materiality_floor\(\s*\)")
WORKFLOW = os.path.join(PROJECT_ROOT, ".github", "workflows", "dbt-checks.yml")


def _files():
    for sub in ("models", "macros", "tests"):
        for root, _dirs, names in os.walk(os.path.join(DBT, sub)):
            for name in names:
                if name.endswith((".sql", ".yml", ".yaml")):
                    yield os.path.join(root, name)


def _read(path):
    with open(path, encoding="utf-8") as f:
        return f.read()


class MaterialityFloor(unittest.TestCase):

    def test_the_macros_and_the_relation_are_defined_once(self):
        content = _read(MACROS)
        self.assertIn("macro materiality_floor(group_expr", content)
        self.assertIn("macro currency_materiality_floor(currency_expr)", content)
        self.assertIn("macro group_materiality_floors()", content)
        # the relation reads the root row's declared floor and the currency's minor unit
        self.assertIn("g.materiality_floor", content)
        self.assertIn("c.minor_unit", content)
        self.assertIn("where g.data_area_id = ''", content)
        # an unresolved group throws, naming the issue and the inspection model
        self.assertIn("throwIf(not mapContains(", content)
        self.assertIn("gold_materiality_floor", content)

    def test_no_materiality_literal_outside_the_macro_file(self):
        hits = []
        for path in _files():
            if path in ALLOWED_LITERAL:
                continue
            for n, line in enumerate(_read(path).splitlines(), 1):
                if LITERAL in line:
                    hits.append(f"{os.path.relpath(path, PROJECT_ROOT)}:{n}")
        self.assertFalse(hits, f"{len(hits)} lines repeat {LITERAL}; use materiality_floor(<group>):\n" + "\n".join(hits))

    def test_every_call_names_its_group_or_currency(self):
        """The argument-less call returned one constant for every group (option A, rejected).
        Every call site names the group its amount belongs to, or the currency the amount is
        in; the macro file alone may still spell the bare form in its commentary."""
        hits = []
        for path in _files():
            if path == MACROS:
                continue
            for n, line in enumerate(_read(path).splitlines(), 1):
                if BARE_CALL.search(line):
                    hits.append(f"{os.path.relpath(path, PROJECT_ROOT)}:{n}: {line.strip()}")
        self.assertFalse(hits, f"{len(hits)} argument-less materiality_floor() calls:\n" + "\n".join(hits))

    def test_the_inspection_model_and_its_refusal_exist(self):
        model = os.path.join(DBT, "models", "gold", "gold_materiality_floor.sql")
        test = os.path.join(DBT, "tests", "assert_materiality_floor_resolved.sql")
        self.assertTrue(os.path.exists(model), model)
        self.assertTrue(os.path.exists(test), test)
        self.assertIn("group_materiality_floors()", _read(model))
        self.assertIn("where resolved = 0", _read(test))
        for name in ("declared_floor", "default_floor", "effective_floor", "floor_source", "problem"):
            self.assertIn(name, _read(model), name)

    def test_ci_runs_this_test_and_watches_its_inputs(self):
        wf = _read(WORKFLOW)
        self.assertIn("python -m unittest -v tests.test_materiality_literal", wf)
        self.assertEqual(wf.count("- 'tests/test_materiality_literal.py'"), 2,
                         "list this test under both the push and pull_request path filters")


if __name__ == "__main__":
    unittest.main()
