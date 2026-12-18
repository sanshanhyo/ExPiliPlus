"""Build contracts without a Flutter engine, remote or native signing."""
import json
from pathlib import Path
import sys
import unittest

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / ".github/scripts"))
sys.path.insert(0, str(ROOT / "lib/scripts"))
from check_diagnostics import counts, regressions
from verify_release_tag import verify_metadata


class BuildContracts(unittest.TestCase):
    def test_release_tag_and_build_number(self):
        manifest = "name: fixture\nversion: 1.1.0-dev.2+11025\n"
        values = {"pili.name": "1.1.0-dev.2", "pili.code": 11025,
                  "pili.hash": "abc", "pili.release": True}
        verify_metadata("v1.1.0-dev.2", "abc", manifest, values, [5956, 11024])
        for key, wrong in (("pili.name", "1.1.0"), ("pili.code", 11024),
                           ("pili.hash", "def"), ("pili.release", False)):
            with self.assertRaises(ValueError):
                verify_metadata("v1.1.0-dev.2", "abc", manifest, {**values, key: wrong}, [])
        with self.assertRaises(ValueError):
            verify_metadata("v1.1.0-dev.2", "abc", manifest, values, [11025])
        with self.assertRaises(ValueError):
            verify_metadata("v1.1.0", "abc", manifest, values, [])

    def test_new_lint_and_fatal_error(self):
        sample = f"WARNING|TYPE|UNUSED_IMPORT|{ROOT}/lib/main.dart|2|5|8|Unused|import\n"
        before = counts(sample, ROOT)
        self.assertFalse(list(regressions(before, before)))
        self.assertEqual(list(regressions(counts(sample * 2, ROOT), before)),
                         ["lib/main.dart: WARNING/UNUSED_IMPORT: 1 -> 2"])
        with self.assertRaises(ValueError):
            counts(sample.replace("WARNING", "ERROR"), ROOT)
        with self.assertRaises(ValueError):
            counts("Unexpected analyzer failure", ROOT)

    def test_diagnostic_budget_cannot_include_errors(self):
        budget = json.loads((ROOT / "lib/scripts/diagnostics.json").read_text())
        for path, rules in budget.items():
            self.assertFalse(Path(path).is_absolute())
            for rule, count in rules.items():
                self.assertRegex(rule, r"^(INFO|WARNING)/[A-Z0-9_]+$")
                self.assertGreater(count, 0)

    def test_ci_uses_private_uncached_builds(self):
        for file in (ROOT / ".github/workflows").glob("*.yml"):
            body = file.read_text()
            for line in body.splitlines():
                if "lib/scripts/patch.ps1" in line:
                    self.assertIn("-HostedRunner", line)
                    self.assertNotRegex(body, r"(?m)^\s*cache: true$")
        ci = (ROOT / ".github/workflows/test.yml").read_text()
        self.assertNotIn("refs/heads/feat/bili-syncplay", ci)
        self.assertIn("feat/desktop-1.1.0-refactor", ci)
        self.assertIn("PERF_FRAMEWORK_ONLY=true", ci)
        self.assertIn("permissions:\n  contents: read", ci)
        self.assertNotIn("secrets.", ci)
        self.assertNotIn("softprops/action-gh-release", ci)


if __name__ == "__main__":
    unittest.main()
