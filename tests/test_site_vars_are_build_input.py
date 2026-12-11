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


# --- review of konsolidat#420 -------------------------------------------------

MAKEFILE = os.path.join(ROOT, "Makefile")
COMPOSE_FILES = sorted(
    [p for p in os.listdir(ROOT) if re.match(r"docker-compose.*\.ya?ml$", p)]
    + [os.path.join("docker", "demo", p) for p in os.listdir(os.path.join(ROOT, "docker", "demo"))
       if re.match(r"docker-compose.*\.ya?ml$", p)])
SHELL_CALLERS = [DEPLOY, DEMO, MAKEFILE] + sorted(
    os.path.join(ROOT, "scripts", p) for p in os.listdir(os.path.join(ROOT, "scripts")) if p.endswith(".sh"))
#: dbt verbs that build nothing and may run without the declaration.
NON_BUILDING_VERBS = ("show", "compile", "parse", "ls", "list", "debug", "deps", "clean", "docs")


def _compose_dbt_init_block(text):
    """The lines of the top-level `dbt_init:` service block, or []."""
    lines = text.splitlines()
    out, inside = [], False
    for line in lines:
        if re.match(r"^  dbt_init:\s*$", line):
            inside = True
            continue
        if inside:
            if line.strip() and not line.startswith("    "):
                break
            out.append(line)
    return out


def _invocations(text):
    """Lines that invoke dbt_init or dbt build/run, with shell variables that
    hold a dbt_init command expanded to the lines that use them."""
    def code(line):
        """The line without its quoted strings and its comment: a message, a
        `step="dbt build"` label or a Makefile `##` help text is not a call."""
        line = re.sub(r"\"[^\"]*\"|'[^']*'", '""', line)
        return line.split("#", 1)[0]

    lines = [l for l in text.splitlines() if code(l).strip()]
    out = []
    for line in lines:
        m = re.match(r"^([A-Z_]+)=.*dbt_init", line)
        if m:
            var = m.group(1)
            out += [l for l in lines if f"${var}" in l or f"${{{var}}}" in l]
            continue
        if ("dbt_init" in code(line) and re.search(r"\brun\b", code(line))) \
                or re.search(r"\bdbt (build|run)\b", code(line)):
            out.append(line)
    return out


class NoBuildAtTheDefaultsAnywhere(unittest.TestCase):
    """Review of #420: docker-compose's dbt_init kept `command: ["build", ...]`
    with no --vars, so `make up`, `make dbt` and a hand
    `docker compose run dbt_init` built at the product defaults. The service
    has no default command; every caller passes the verb and the declaration."""

    def test_compose_dbt_init_has_no_default_command(self):
        self.assertTrue(COMPOSE_FILES)
        for rel in COMPOSE_FILES:
            block = _compose_dbt_init_block(_read(os.path.join(ROOT, rel)))
            offending = [l for l in block if re.match(r"^\s+command:", l)]
            self.assertEqual(offending, [], f"{rel}: dbt_init has a default command; a bare run would build at the defaults")

    def test_every_dbt_init_or_dbt_build_invocation_passes_vars(self):
        problems = []
        for path in SHELL_CALLERS:
            if not os.path.isfile(path):
                continue
            for line in _invocations(_read(path)):
                if "--vars" in line:
                    continue
                verb = re.search(r"dbt_init\s+(\w+)|\$\{?[A-Z_]+\}?\s+(\w+)", line)
                verb = (verb.group(1) or verb.group(2)) if verb else None
                if verb in NON_BUILDING_VERBS:
                    continue
                problems.append(f"{os.path.relpath(path, ROOT)}: {line.strip()}")
        self.assertEqual(problems, [], "dbt would build at the product defaults here:\n  " + "\n  ".join(problems))


class TheDeclarationsErrorsAreKept(unittest.TestCase):
    """Review of #420: bench's stderr went to /dev/null, so a failed read of the
    declaration said only "printed nothing". It is captured and shown."""

    def _check(self, path):
        text = _read(path)
        for line in text.splitlines():
            if PRINTER in line and "$(" in line and not line.lstrip().startswith("#"):
                self.assertNotIn("2>/dev/null", line, f"{os.path.relpath(path, ROOT)} discards bench's stderr: {line.strip()}")
                self.assertRegex(line, r"2>\s*\"?\$", f"{os.path.relpath(path, ROOT)} must capture bench's stderr to a file: {line.strip()}")
        self.assertRegex(text, r"tail -n? ?\d+ \"?\$\{?[A-Za-z_]*(ERR|err)", "the captured stderr's tail is printed when the read fails")

    def test_deploy(self):
        self._check(DEPLOY)

    def test_demo(self):
        self._check(DEMO)


class TheUpgradePathIsEnforced(unittest.TestCase):
    """Review of #420: an existing stack's checkout still carries the spliced
    konsol-managed block as an uncommitted edit. deploy.sh stops before Step 1
    and names the one command that clears it."""

    def test_deploy_refuses_a_spliced_project_file(self):
        text = _read(DEPLOY)
        guard = re.search(r'grep -q[a-zA-Z]* ["\']?konsol-managed["\']? dbt_project/dbt_project\.yml', text)
        self.assertIsNotNone(guard, "deploy.sh does not check dbt_project.yml for a konsol-managed splice")
        after = text[guard.end():guard.end() + 1200]
        self.assertIn("git checkout -- dbt_project/dbt_project.yml", after)
        self.assertRegex(after, r"exit 1")
        self.assertLess(guard.start(), text.index("Step 1/5"), "the check runs before Step 1")


class TheShippedCalendarDeclaresNoExtraPeriod(unittest.TestCase):
    """Review of #420, konsol#287 principle: a run without --vars gets no
    undeclared calendar. konsol always passes fiscal_extra_periods, [] when the
    site declares none; the committed default is the same []."""

    def test_fiscal_extra_periods_default_is_empty(self):
        text = _read(PROJECT_YML)
        block = text.split("\nvars:\n", 1)[1].split("\nmodels:\n", 1)[0]
        m = re.search(r"^  fiscal_extra_periods:(.*?)(?=^  [a-z_]+:|\Z)", block, re.S | re.M)
        self.assertIsNotNone(m, "no fiscal_extra_periods key under vars")
        self.assertEqual(m.group(1).strip(), "[]", "dbt_project.yml ships an example calendar (periods 0/13)")


if __name__ == "__main__":
    unittest.main()
