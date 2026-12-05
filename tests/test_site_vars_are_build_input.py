"""konsol#167, option A (decided by Deepak Pai, 27 Nov 2026): site configuration
is build INPUT, never an edit of this project.

konsol used to splice a site's Dimensions, trial-balance Measures and Fiscal
Periods into a marker-delimited block of dbt_project.yml, and its Build Models
into a second block, on every publish and migrate: the deploy checkout was
dirtied by a program, the shipped file differed per site, and a hand edit was
"re-applied after the pull". Now konsol passes the declaration as ``--vars``
on every dbt run it makes (konsol.build_command), and dbt_project.yml carries
product defaults only.

This guard pins the konsolidat side:

1. dbt_project.yml has no konsol-managed marker: nothing regenerates it.
2. Every dbt build this repo's scripts run on a live site (deploy.sh step 5,
   docker/demo/demo.sh reset) passes the site's declaration, fetched from
   konsol (``bench execute konsol.dbt_config.print_site_dbt_vars``). Without
   it the build runs at the product defaults and the on-run-start guard
   refuses it on every site with a dimension, or, on a site without one,
   builds a shape the next governed build refuses.
3. The guard's refusal names the fix that exists (``--vars``), not the migrate
   that no longer writes anything.
4. check_gold_domains.py no longer tells the reader that a Build Model doc
   generates the tag: the tag is hand-maintained here and konsol mirrors it.

Plain unittest, static source, no third-party imports.
`python -m unittest -v tests.test_site_vars_are_build_input`
"""
import os
import re
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PROJECT_YML = os.path.join(ROOT, "dbt_project", "dbt_project.yml")
GUARD = os.path.join(ROOT, "dbt_project", "macros", "dimension_shape_guard.sql")
DEPLOY = os.path.join(ROOT, "deploy.sh")
DEMO = os.path.join(ROOT, "docker", "demo", "demo.sh")
CHECK = os.path.join(ROOT, "scripts", "check_gold_domains.py")
PRINTER = "konsol.dbt_config.print_site_dbt_vars"


def _read(path):
    with open(path, encoding="utf-8") as f:
        return f.read()


def _dbt_build_lines(text):
    """Lines that run dbt build through the dbt_init service."""
    return [line for line in text.splitlines()
            if "dbt_init" in line and re.search(r"\bbuild\b", line) and not line.lstrip().startswith("#")]


class NothingRegeneratesTheProject(unittest.TestCase):
    def test_no_konsol_managed_marker(self):
        text = _read(PROJECT_YML)
        self.assertNotIn("konsol-managed", text,
                         "dbt_project.yml still carries a konsol-managed marker block (konsol#167)")
        self.assertNotIn("regenerated; do not edit by hand", text)

    def test_the_shipped_vars_are_named_as_defaults(self):
        text = _read(PROJECT_YML)
        self.assertIn("--vars", text, "the vars block says konsol passes the site's values as --vars")
        self.assertIn("konsol#167", text)


class EveryLiveBuildPassesTheSiteVars(unittest.TestCase):
    def _check(self, path):
        text = _read(path)
        lines = _dbt_build_lines(text)
        self.assertTrue(lines, f"{os.path.relpath(path, ROOT)}: no dbt_init build line found")
        for line in lines:
            self.assertIn("--vars", line, f"{os.path.relpath(path, ROOT)} builds without --vars: {line.strip()}")
        self.assertIn(PRINTER, text,
                      f"{os.path.relpath(path, ROOT)} must fetch the declaration from konsol ({PRINTER})")

    def test_deploy_step_5(self):
        self._check(DEPLOY)

    def test_demo_reset(self):
        self._check(DEMO)

    def test_deploy_stops_when_the_declaration_cannot_be_read(self):
        """A missing declaration is not a build at defaults: the deploy must
        refuse, not warn and continue."""
        text = _read(DEPLOY)
        step = text.split(PRINTER, 1)[1][:1500] if PRINTER in text else ""
        self.assertRegex(step, r"exit 1", "deploy.sh continues after failing to read the site's dbt vars")


class TheGuardNamesTheRealFix(unittest.TestCase):
    def test_message(self):
        text = _read(GUARD)
        self.assertNotIn("konsol migrate", text, "the migrate writes nothing any more (konsol#167)")
        self.assertNotIn("regenerate the vars in dbt_project.yml", text)
        self.assertIn("--vars", text)


class TheDomainCheckDescribesHandMaintainedTags(unittest.TestCase):
    def test_wording(self):
        text = _read(CHECK)
        self.assertNotIn("generates its domain: tag", text)
        self.assertNotIn("do not hand-edit the generated YAML", text)
        self.assertIn("konsol#167", text)


if __name__ == "__main__":
    unittest.main()
