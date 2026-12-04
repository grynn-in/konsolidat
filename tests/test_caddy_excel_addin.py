"""Every Caddy site that serves konsol serves the Excel add-in's files with
CORS and framing headers.

Excel on the web fetches the add-in's functions.json from another origin to
register the K.* custom-function names. Without `Access-Control-Allow-Origin`
on that response the names never register, and every =K.*() cell shows
#NAME?. The headers lived only in the main site block, so a second site
appended beside it (the example stacks' vhosts) served the add-in with no
CORS header. The headers are now one snippet, `(konsol_excel_addin)`, and
every site block imports it.
"""
import os
import re
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MAIN = os.path.join(ROOT, "docker", "caddy", "Caddyfile")
DEMO_DIR = os.path.join(ROOT, "docker", "demo")
SNIPPET = "konsol_excel_addin"


def _read(path):
    with open(path) as f:
        return f.read()


def _caddyfiles():
    files = [MAIN]
    files += sorted(
        os.path.join(DEMO_DIR, n) for n in os.listdir(DEMO_DIR)
        if n.startswith("Caddyfile"))
    return files


def _site_blocks(text):
    """Top-level site blocks: (address, body). Skips snippets `(name) {` and
    the global options block `{`."""
    blocks, i, lines = [], 0, text.splitlines()
    while i < len(lines):
        line = lines[i]
        if line and not line[0].isspace() and not line.startswith("#") \
                and line.rstrip().endswith("{"):
            head = line.rstrip()[:-1].strip()
            depth, body = 1, []
            i += 1
            while i < len(lines) and depth:
                depth += lines[i].count("{") - lines[i].count("}")
                body.append(lines[i])
                i += 1
            if head and not head.startswith("("):
                blocks.append((head, "\n".join(body)))
            continue
        i += 1
    return blocks


def _snippet_body(text):
    m = re.search(r"^\(%s\)\s*\{\n(.*?)^\}" % SNIPPET, text, re.M | re.S)
    return m.group(1) if m else None


class CaddyExcelAddin(unittest.TestCase):
    def test_snippet_defined_with_cors_on_functions_json(self):
        body = _snippet_body(_read(MAIN))
        self.assertIsNotNone(body, "docker/caddy/Caddyfile defines no (%s) snippet" % SNIPPET)
        self.assertIn("/assets/konsol/excel-addin/functions.json", body)
        self.assertGreaterEqual(body.count('Access-Control-Allow-Origin "*"'), 3)
        self.assertGreaterEqual(body.count('frame-ancestors *'), 3)

    def test_every_site_block_imports_the_snippet(self):
        missing, seen = [], 0
        for path in _caddyfiles():
            for head, body in _site_blocks(_read(path)):
                seen += 1
                if not re.search(r"^\s*import\s+%s\b" % SNIPPET, body, re.M):
                    missing.append("%s: %s" % (os.path.relpath(path, ROOT), head))
        self.assertGreaterEqual(seen, 2, "expected the main site and the example vhosts")
        self.assertEqual(missing, [], "site blocks without `import %s`" % SNIPPET)

    def test_no_site_block_repeats_the_addin_matchers(self):
        repeats = []
        for path in _caddyfiles():
            for head, body in _site_blocks(_read(path)):
                if "excel-addin" in body:
                    repeats.append("%s: %s" % (os.path.relpath(path, ROOT), head))
        self.assertEqual(repeats, [], "add-in headers belong in the snippet only")


if __name__ == "__main__":
    unittest.main()
