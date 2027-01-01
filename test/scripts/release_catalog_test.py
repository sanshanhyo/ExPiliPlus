"""Verify upgrade contracts without tags, secrets, app installs or network."""
import base64
import hashlib
import json
from pathlib import Path
import plistlib
import sys
import tempfile
import unittest

import yaml

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / ".github/scripts"))
from release_catalog import PACKAGES, prepare, series_files


class ReleaseCatalog(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.series = self.root / "releases/2.0"
        self.series.mkdir(parents=True)
        self.packages = self.root / "packages"
        self.packages.mkdir()
        self.out = self.root / "release"
        (self.root / "pubspec.yaml").write_text("version: 2.0.0+20000\n")
        (self.series / "version.yaml").write_text(
            'series: "2.0"\nname: Gamemode ONE\nicon: icon.webp\n'
            'theme:\n  light: "#7955D9"\n  dark: "#C8AAFF"\n'
        )
        self.icon = self.series / "icon.webp"
        self.icon.write_bytes(base64.b64decode(
            "UklGRiIAAABXRUJQVlA4IBYAAAAwAQCdASoBAAEADsD+JaQAA3AAAAAA"
        ))
        (self.series / "2.0.0.md").write_text("# 更新日志\n", encoding="utf-8")
        for platform, patterns in PACKAGES.items():
            if platform != "linux":
                for pattern in patterns:
                    name = "Yuri_" + pattern.format("2.0.0")
                    (self.packages / name).write_bytes(name.encode())

    def test_manifest_and_v1_download_matching(self):
        (self.series / "2.0.0.en-US.md").write_text("# Changelog")
        result = prepare(self.root, "v2.0.0", self.packages, self.out)
        self.assertEqual(json.loads((self.out / "update.json").read_text()), result)
        self.assertEqual(result["theme"]["dark"], "#C8AAFF")
        self.assertEqual(result["codename"], "Gamemode ONE")
        self.assertEqual(result["build"], 20000)
        self.assertEqual(result["channel"], "stable")
        self.assertEqual(set(result["changelog"]), {"zh-CN", "en-US"})
        self.assertEqual((self.out / "changelog.md").read_bytes(), (self.series / "2.0.0.md").read_bytes())
        self.assertEqual(len(result["assets"]), 7)
        for entry in result["assets"] + list(result["changelog"].values()) + [result["icon"]]:
            file = (self.packages if "arch" in entry else self.out) / entry["name"]
            self.assertEqual(entry["size"], file.stat().st_size)
            self.assertEqual(entry["sha256"], hashlib.sha256(file.read_bytes()).hexdigest())
            self.assertEqual(entry["url"], f"https://github.com/sanshanhyo/ExPiliPlus/releases/download/v2.0.0/{file.name}")
        names = [p.name for p in self.packages.iterdir()] + [p.name for p in self.out.iterdir()]
        for keyword, extension in (("windows", "exe"), ("windows", "zip"), ("macos", ""),
                                   ("ios", ""), ("arm64-v8a", ""), ("armeabi-v7a", ""), ("x86_64", "")):
            matched = [name for name in names if keyword in name and name.endswith(extension)]
            self.assertEqual(len(matched), 1)
            self.assertTrue(matched[0].startswith("Yuri_"))

    def test_missing_inputs_cannot_publish(self):
        with self.assertRaises(ValueError):
            series_files(self.root, "v2.0.1")
        (self.packages / "Yuri_ios_2.0.0.ipa").unlink()
        with self.assertRaises(ValueError):
            prepare(self.root, "v2.0.0", self.packages, self.out)
        self.assertFalse(self.out.exists())
        notes = self.series / "2.0.0.md"
        notes.write_text("  ")
        with self.assertRaises(ValueError):
            series_files(self.root, "v2.0.0")
        notes.write_text("Changes")
        self.icon.unlink()
        with self.assertRaises(ValueError):
            series_files(self.root, "v2.0.0")

    def test_patch_version_inherits_theme_but_has_own_notes(self):
        (self.root / "pubspec.yaml").write_text("version: 2.0.1+20001\n")
        with self.assertRaises(ValueError):
            series_files(self.root, "v2.0.1")
        (self.series / "2.0.1.md").write_text("Patch")
        metadata, icon, logs = series_files(self.root, "v2.0.1")
        self.assertEqual(metadata["codename"], "Gamemode ONE")
        self.assertEqual(icon, self.icon)
        self.assertEqual(logs["zh-CN"].read_text(), "Patch")


class PlatformIdentity(unittest.TestCase):
    def test_expiliplus_identity_preserved(self):
        identity = "io.github.sanshanhyo.expiliplus"
        self.assertIn(f'applicationId = "{identity}"', (ROOT / "android/app/build.gradle.kts").read_text())
        project = (ROOT / "ios/Runner.xcodeproj/project.pbxproj").read_text()
        self.assertGreaterEqual(project.count(f"PRODUCT_BUNDLE_IDENTIFIER = {identity};"), 2)
        self.assertIn(f"PRODUCT_BUNDLE_IDENTIFIER = {identity}\n",
                      (ROOT / "macos/Runner/Configs/AppInfo.xcconfig").read_text())
        mac = plistlib.loads((ROOT / "macos/Runner/Info.plist").read_bytes())
        self.assertTrue(mac["LSMultipleInstancesProhibited"])
        rc = (ROOT / "windows/runner/Runner.rc").read_text()
        self.assertIn('"CompanyName", "ExPiliplus contributors"', rc)
        self.assertIn('"ProductName", "ExPiliplus"', rc)
        self.assertIn('set(BINARY_NAME "expiliplus")', (ROOT / "windows/CMakeLists.txt").read_text())
        installer = ROOT / "windows/packaging/exe"
        self.assertEqual(yaml.safe_load((installer / "make_config.yaml").read_text())["app_id"],
                         "d93c373c-8471-4fff-a5d0-9b73c0e37b4f")
        setup = (installer / "inno_setup.iss").read_text()
        self.assertIn("UsePreviousAppDir=yes", setup)
        self.assertNotIn("taskkill", setup)

    def test_only_aggregate_build_can_publish(self):
        publisher = ROOT / ".github/workflows/build.yml"
        jobs = yaml.safe_load(publisher.read_text())["jobs"]
        self.assertEqual(set(jobs["publish"]["needs"]), {"android", "ios", "mac", "win_x64", "linux_x64"})
        self.assertIn("inputs.tag != ''", jobs["publish"]["if"])
        for name in ("android", "ios", "mac", "win_x64", "linux_x64"):
            self.assertEqual(jobs[name]["permissions"], {"contents": "read"})
            self.assertEqual(jobs[name]["needs"], "preflight")
            if name != "android":
                workflow = (ROOT / jobs[name]["uses"]).read_text()
                self.assertNotIn("action-gh-release", workflow)
                self.assertNotIn("gh release create", workflow)

    def test_dev_artifacts_cannot_publish_or_use_production_signing(self):
        workflows = ROOT / ".github/workflows"
        dev = yaml.safe_load((workflows / "dev.yml").read_text())
        triggers = dev.get('on', dev.get(True))
        self.assertEqual(triggers['push']['branches'], ['dev-build/**'])
        self.assertEqual(set(triggers), {'push', 'workflow_dispatch'})
        self.assertEqual(set(triggers['workflow_dispatch']['inputs']), {'android', 'windows'})
        self.assertEqual(dev['permissions'], {'contents': 'read'})
        jobs = dev['jobs']
        self.assertTrue(jobs['windows']['with']['dev'])
        self.assertEqual(set(jobs['android']['secrets']), {
            'YURI_DEV_KEYSTORE_BASE64', 'YURI_DEV_KEYSTORE_PASSWORD',
        })
        for job in jobs.values():
            self.assertNotIn('needs', job)
            body = (ROOT / job['uses']).read_text()
            for forbidden in ('contents: write', 'SIGN_KEYSTORE_BASE64', 'gh release create', 'action-gh-release', 'mirror_lanzou'):
                self.assertNotIn(forbidden, body)
        release = yaml.safe_load((workflows / 'build.yml').read_text())
        condition = release['jobs']['publish']['if']
        self.assertIn('inputs.confirm_release', condition)
        self.assertIn("github.ref == 'refs/heads/main'", condition)
