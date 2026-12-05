"""konsolidat#169 + #170 (and #153): `scripts/build_consolidation_report.py` is retired.

Decided by Deepak Pai, 27 Nov 2026 (option A on konsolidat#169): the pre-Desk
consolidation report script, its sub-section classifier and both their tests
are removed. Every number the script produced now comes from konsol's governed
statements, worksheet and exports, each download recorded as a Close Event.
Rejected: fixing the two windowing defects and adding a CI smoke run (B), or
a partial fix kept as an engineer tool (C).

This guard fails when any of the retired files comes back, or when any tracked
file names them again (a CI step, a path filter, a doc, an import).

Plain unittest, static source, no third-party imports.
`python -m unittest -v tests.test_report_script_retired`
"""
import os
import subprocess
import unittest

PROJECT_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RETIRED_FILES = (
    "scripts/build_consolidation_report.py",
    "scripts/report_subsections.py",
    "tests/test_consolidation_report.py",
    "tests/test_report_subsections.py",
)
RETIRED_NAMES = ("build_consolidation_report", "report_subsections")
SELF = os.path.relpath(os.path.abspath(__file__), PROJECT_ROOT)


def _tracked_files():
    out = subprocess.run(
        ["git", "ls-files", "-z"], cwd=PROJECT_ROOT, check=True, capture_output=True
    ).stdout
    return [p.decode() for p in out.split(b"\0") if p]


def _hits():
    found = []
    for rel in _tracked_files():
        if rel == SELF:
            continue
        path = os.path.join(PROJECT_ROOT, rel)
        if not os.path.isfile(path):
            continue
        with open(path, "rb") as f:
            for n, line in enumerate(f, 1):
                if any(name.encode() in line for name in RETIRED_NAMES):
                    found.append(f"{rel}:{n}")
    return found


class ReportScriptRetired(unittest.TestCase):
    def test_repo_scanned(self):
        files = _tracked_files()
        self.assertIn(".github/workflows/dbt-checks.yml", files, "git ls-files returned no workflow: the scan would pass on nothing")
        self.assertIn(SELF, files, f"{SELF} is not tracked: commit it, or the scan is not of the repo")

    def test_retired_files_are_gone(self):
        present = [p for p in RETIRED_FILES if os.path.exists(os.path.join(PROJECT_ROOT, p))]
        self.assertEqual(present, [], f"retired by konsolidat#169 (decided 27 Nov 2026), still present: {present}")

    def test_nothing_names_the_retired_script(self):
        hits = _hits()
        self.assertEqual(
            hits, [],
            f"{' / '.join(RETIRED_NAMES)} named in {len(hits)} place(s); the script is retired (konsolidat#169): {hits}",
        )


if __name__ == "__main__":
    unittest.main()
