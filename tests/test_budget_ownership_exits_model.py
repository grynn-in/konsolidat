"""konsol#552 D2 (Q2 b): gold_budget_ownership_exits, the budget's own copy of
the ownership exit events.

Rule #358 F1 (tests/test_consolidation_core_exits_relation.py): a
`tag:domain:scenarios` build must not read the actuals table
gold_ownership_exits. So the budget layer reads this model instead.

It differs from gold_ownership_exits in one way. ownership_exits() leaves out a
link ended by a full Business Disposal, because the actuals disposal journal
covers it. The budget has no disposal journal, so this model calls
ownership_exits(include_disposals=true) and labels each row with exit_kind
('bare' or 'disposal'), so the layer can post a disposal end against
disposal_gain_loss_account.

Plain unittest, static source: `python -m unittest -v tests.test_budget_ownership_exits_model`
"""
import os
import re
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DBT = os.path.join(ROOT, "dbt_project")
BUDGET = os.path.join(DBT, "models", "gold", "gold_budget_ownership_exits.sql")
ACTUALS = os.path.join(DBT, "models", "gold", "gold_ownership_exits.sql")
MACRO = os.path.join(DBT, "macros", "ownership_exits.sql")
PROJECT_YML = os.path.join(DBT, "dbt_project.yml")
MODELS_YML = os.path.join(DBT, "models", "gold", "_gold__models.yml")


def read(path):
    with open(path) as f:
        return f.read()


def strip_comments(text):
    return re.sub(r"\{#.*?#\}", "", text, flags=re.S)


def output_columns(sql):
    """Aliases of the outer select: `... as name` at line end."""
    body = strip_comments(sql)
    return re.findall(r"\bas\s+(\w+)\s*,?\s*$", body.split("from {{")[0], flags=re.M)


class BudgetOwnershipExitsModel(unittest.TestCase):
    def test_model_exists(self):
        self.assertTrue(os.path.exists(BUDGET), BUDGET)

    def test_scenarios_tag(self):
        yml = read(PROJECT_YML)
        m = re.search(r"gold_budget_ownership_exits:\s*\n\s*\+tags:\s*\[([^\]]*)\]", yml)
        self.assertIsNotNone(m, "gold_budget_ownership_exits has no tags in dbt_project.yml")
        self.assertIn("'domain:scenarios'", m.group(1))
        self.assertNotIn("domain:actuals", m.group(1))

    def test_calls_macro_with_disposals(self):
        sql = strip_comments(read(BUDGET))
        self.assertRegex(sql, r"ownership_exits\(\s*include_disposals\s*=\s*true\s*,\s*include_retained_steps\s*=\s*false\s*\)")
        self.assertNotIn("ref('gold_ownership_exits')", sql)

    def test_budget_takes_no_retained_step(self):
        """konsolidat#310 K2.4d: a descendant's step to equity under an ancestor's retained 'equity' stake is an
        actuals exit only; the budget leaves it out until konsol#660 B1."""
        macro = strip_comments(read(MACRO))
        self.assertIn("{%- if include_retained_steps %}", macro)
        self.assertRegex(strip_comments(read(BUDGET)), r"include_retained_steps\s*=\s*false")

    def test_columns_are_actuals_plus_exit_kind(self):
        actual = output_columns(read(ACTUALS))
        budget = output_columns(read(BUDGET))
        self.assertEqual(len(actual), 13, actual)  # cut_date: konsolidat#652 review, finding 1; own_link_ended: PR #424 re-review round 3, finding 1
        self.assertEqual(budget, actual + ["exit_kind"])

    def test_actuals_still_exclude_disposals(self):
        self.assertRegex(strip_comments(read(ACTUALS)), r"ownership_exits\(\s*\)")
        macro = strip_comments(read(MACRO))
        self.assertRegex(macro, r"macro ownership_exits\(\s*include_disposals\s*=\s*false\s*,\s*include_retained_steps\s*=\s*true\s*\)")
        self.assertIn("ended_by_own_disposal", macro)

    def test_documented(self):
        self.assertIn("name: gold_budget_ownership_exits", read(MODELS_YML))


if __name__ == "__main__":
    unittest.main()
