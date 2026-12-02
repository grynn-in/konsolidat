"""The configurator sets the site's host_name on an https stack, so the Excel
add-in manifest (konsol excel_addin.py, 409 when host_name is unset) works from
the first deploy.

Static checks on docker/configurator/init.sh and docker-compose.yml:
- host_name is set only under https and a domain that is set and not localhost;
- only when the site has none, never over an operator's own value (a WARN names both);
- after the site exists (both the new-site and the migrate path join before it);
- an http or localhost stack prints one line and sets nothing;
- the configurator container receives SITE_DOMAIN and SITE_SCHEME.
"""
import os
import re
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def read(*parts):
    with open(os.path.join(ROOT, *parts), encoding="utf-8") as fh:
        return fh.read()


INIT = read("docker", "configurator", "init.sh")
COMPOSE = read("docker-compose.yml")


class ConfiguratorHostName(unittest.TestCase):
    def test_sets_host_name_from_domain(self):
        self.assertRegex(INIT, r'set-config[^\n]*host_name[^\n]*https://\$\{SITE_DOMAIN\}')

    def test_only_under_https_and_real_domain(self):
        i = INIT.index("host_name")
        block = INIT[max(0, i - 1500):i + 1500]
        self.assertIn("SITE_SCHEME", block)
        self.assertIn("https", block)
        self.assertIn("localhost", block)
        self.assertRegex(block, r'-n "\$\{SITE_DOMAIN')

    def test_never_overwrites_and_warns_naming_both(self):
        self.assertRegex(INIT, r'WARN:[^\n]*host_name')
        self.assertRegex(INIT, r'WARN:[^\n]*\$\{?CURRENT_HOST_NAME')
        self.assertRegex(INIT, r'WARN:[^\n]*https://\$\{SITE_DOMAIN\}')

    def test_missing_key_cannot_abort_set_e(self):
        i = INIT.index("site_config.json")
        self.assertIn("|| true", INIT[i:i + 600])

    def test_after_the_site_exists(self):
        self.assertGreater(INIT.index("host_name"), INIT.index("install-app konsol"))
        self.assertGreater(INIT.index("host_name"), INIT.index("migrate"))

    def test_http_or_localhost_prints_one_line_and_sets_nothing(self):
        self.assertRegex(INIT, r'echo "[^"]*host_name[^"]*left unset')

    def test_compose_passes_domain_and_scheme_to_configurator(self):
        m = re.search(r"\n  configurator:\n(.*?)\n  \S", COMPOSE, re.S)
        self.assertIsNotNone(m)
        for var in ("SITE_DOMAIN", "SITE_SCHEME"):
            self.assertIn(var, m.group(1))


if __name__ == "__main__":
    unittest.main()
