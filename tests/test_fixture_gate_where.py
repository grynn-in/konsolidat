"""fixture_gate: `expect <test> flag <N> <column>=<value>` judges WHICH rows flag,
not only how many (konsolidat#310, PR #424 re-review round 2, finding 2).

assert_disposal_accounts_declared.held_through_parent.must_flag expected `flag 1`.
On 6f55f00 the same deal already flagged 1 row, under the business_combination
field, so the fixture could not tell the held_through refusal from the legacy one.
With `field=held_through` the gate counts the flagged rows that carry the value
and fails the fixture unless all N do.

Plain unittest, no ClickHouse: the parser and where_problems are pure (the row
counter is passed in). `python -m unittest -v tests.test_fixture_gate_where`
"""
import importlib.util
import os
import tempfile
import unittest

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def _gate():
    spec = importlib.util.spec_from_file_location(
        "fixture_gate", os.path.join(REPO, "scripts", "fixture_gate.py"))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def _spec(g, name, directive):
    with tempfile.TemporaryDirectory() as d:
        path = os.path.join(d, name)
        with open(path, "w", encoding="utf-8") as f:
            f.write(directive + "\nINSERT INTO epm_staging.entities (data_area_id) VALUES ('ZZA');\n")
        return g.spec(path)


class Where(unittest.TestCase):
    def test_the_directive_parses_column_and_value(self):
        g = _gate()
        s = _spec(g, "assert_disposal_accounts_declared.x.must_flag.sql",
                  "-- gate: expect assert_disposal_accounts_declared flag 1 field=held_through")
        self.assertEqual(s["expect"], [("assert_disposal_accounts_declared", "flag", 1)])
        self.assertEqual(s["where"], {"assert_disposal_accounts_declared": ("field", "held_through")})

    def test_a_filter_on_pass_or_without_equals_is_refused(self):
        g = _gate()
        for directive in ("-- gate: expect assert_disposal_accounts_declared pass 1 field=held_through",
                          "-- gate: expect assert_disposal_accounts_declared flag 1 held_through"):
            with self.assertRaises(SystemExit):
                _spec(g, "assert_disposal_accounts_declared.x.must_flag.sql", directive)

    def test_the_wrong_field_fails_and_the_right_one_passes(self):
        g = _gate()
        s = {"expect": [("t", "flag", 1)], "where": {"t": ("field", "held_through")}}
        results = {"t": ("test", "fail", 1, "")}
        rows = {"held_through": 0, "business_combination": 1}
        wrong = g.where_problems(s, results, {"t": "select 1"}, lambda sql, col, val: rows[val])
        self.assertEqual(len(wrong), 1)
        self.assertIn("field=held_through, got 0 of 1", wrong[0])
        rows = {"held_through": 1}
        self.assertEqual(g.where_problems(s, results, {"t": "select 1"}, lambda sql, col, val: rows[val]), [])

    def test_no_compiled_sql_is_a_problem_not_a_pass(self):
        g = _gate()
        s = {"expect": [("t", "flag", 1)], "where": {"t": ("field", "x")}}
        problems = g.where_problems(s, {"t": ("test", "fail", 1, "")}, {}, lambda *a: 1)
        self.assertEqual(len(problems), 1)
        self.assertIn("no compiled SQL", problems[0])

    def test_a_second_filter_for_the_same_test_is_refused(self):
        # Round 3, finding 3 (b): the second `expect ... <column>=<value>` used to overwrite the first silently.
        g = _gate()
        with tempfile.TemporaryDirectory() as d:
            path = os.path.join(d, "assert_disposal_accounts_declared.x.must_flag.sql")
            with open(path, "w", encoding="utf-8") as f:
                f.write("-- gate: expect assert_disposal_accounts_declared flag 1 field=held_through\n"
                        "-- gate: expect assert_disposal_accounts_declared flag 1 field=business_combination\n"
                        "INSERT INTO epm_staging.entities (data_area_id) VALUES ('ZZA');\n")
            with self.assertRaises(SystemExit):
                g.spec(path)

    def test_a_column_the_test_does_not_return_is_a_problem_not_a_crash(self):
        # Round 3, finding 3 (a): count_where raised out of run_fixture and aborted the shard.
        g = _gate()
        s = {"expect": [("t", "flag", 1)], "where": {"t": ("feild", "x")}}

        def boom(sql, col, val):
            raise RuntimeError("Code: 47. DB::Exception: Unknown expression identifier `feild`")
        problems = g.where_problems(s, {"t": ("test", "fail", 1, "")}, {"t": "select 1"}, boom)
        self.assertEqual(len(problems), 1)
        self.assertIn("feild", problems[0])
        self.assertIn("could not count", problems[0])

    def test_a_wrong_count_is_left_to_judge(self):
        g = _gate()
        s = {"expect": [("t", "flag", 2)], "where": {"t": ("field", "x")}}
        self.assertEqual(g.where_problems(s, {"t": ("test", "fail", 1, "")}, {"t": "select 1"}, lambda *a: 0), [])


if __name__ == "__main__":
    unittest.main()
