import importlib.util
import json
from pathlib import Path
import plistlib
import shutil
import stat
import subprocess
import sys
import tempfile
import unittest
from unittest import mock
import zipfile


ROOT = Path(__file__).resolve().parents[2]
SPEC = importlib.util.spec_from_file_location("package_ios", ROOT / "tool/package_ios.py")
package_ios = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(package_ios)


class PackageIOSTest(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix="package-ios-test-")
        self.addCleanup(self.temporary.cleanup)
        self.directory = Path(self.temporary.name)
        self.app = self.directory / "Runner.app"
        self.app.mkdir()
        with (self.app / "Info.plist").open("wb") as output:
            plistlib.dump({"CFBundleExecutable": "Runner"}, output)
        self.executable = self.app / "Runner"
        self.executable.write_bytes(b"original-runner")
        self.executable.chmod(0o755)
        self.framework = self.app / "Frameworks/Avfilter.framework"
        self.framework.mkdir(parents=True)
        self.vendor = self.framework / "Avfilter"
        self.vendor.write_bytes(b"original-vendored-framework")
        self.vendor.chmod(0o755)
        self.commands = []
        self.rejected_binary = None
        self.rejection = package_ios.UNSUPPORTED_LINKEDIT
        self.reject_signature = False
        self.invalid_zip = False

    def filetypes(self, path):
        if path.name == "Info.plist":
            return set()
        return {"EXECUTE"} if path.name == "Runner" else {"DYLIB"}

    def run_tool(self, arguments, **options):
        command = [str(value) for value in arguments]
        self.commands.append(command)
        if command[:2] == ["xcrun", "strip"]:
            candidate = Path(command[-1])
            # Even a rejected strip may partially overwrite its input.
            candidate.write_bytes(b"modified-by-strip")
            if candidate.name == self.rejected_binary:
                return subprocess.CompletedProcess(command, 1, "", self.rejection)
        elif command[0] == "codesign":
            if self.reject_signature and "--verify" in command:
                raise subprocess.CalledProcessError(1, command)
        elif command[0] == "ditto":
            if command[1] == "-c":
                payload = Path(command[-2])
                archive = Path(command[-1])
                if self.invalid_zip:
                    archive.write_bytes(b"invalid-zip")
                else:
                    with zipfile.ZipFile(archive, "w", zipfile.ZIP_DEFLATED) as output:
                        for path in sorted(payload.rglob("*")):
                            if path.is_file():
                                output.write(path, path.relative_to(payload.parent))
            else:
                shutil.copytree(command[1], command[2])
        else:
            self.fail(f"Unexpected tool invocation: {command}")
        return subprocess.CompletedProcess(command, 0, "", "")

    def patches(self):
        return (
            mock.patch.object(package_ios, "macho_filetypes", side_effect=self.filetypes),
            mock.patch.object(package_ios.subprocess, "run", side_effect=self.run_tool),
        )

    def package(self):
        output = self.directory / "release.ipa"
        report = self.directory / "report.json"
        arguments = ["package_ios.py", "--app", str(self.app), "--output", str(output), "--report", str(report)]
        filetypes, tools = self.patches()
        with filetypes, tools, mock.patch.object(sys, "argv", arguments):
            package_ios.main()
        return output, json.loads(report.read_text())

    def test_success_strips_copies_preserves_mode_and_verifies_signature(self):
        filetypes, tools = self.patches()
        with filetypes, tools:
            stripped, preserved = package_ios.strip_code(self.app)
        self.assertEqual(len(stripped), 2)
        self.assertEqual(preserved, [])
        self.assertEqual(self.vendor.read_bytes(), b"modified-by-strip")
        self.assertEqual(stat.S_IMODE(self.vendor.stat().st_mode), 0o755)
        self.assertTrue(all(Path(command[-1]) not in {self.vendor, self.executable}
                            for command in self.commands if command[:2] == ["xcrun", "strip"]))
        self.assertEqual(self.commands[-1], ["codesign", "--verify", "--deep", "--strict", "--verbose=2", str(self.app)])

    def test_layout_rejection_keeps_vendor_bytes_and_still_signs_and_packages(self):
        self.rejected_binary = "Avfilter"
        self.rejection = "strip: fatal error: file not in an order that can be processed (" + package_ios.UNSUPPORTED_LINKEDIT + ")"
        original = self.vendor.read_bytes()
        output, report = self.package()
        preserved = report["preserved_frameworks"]
        self.assertEqual(len(preserved), 1)
        self.assertEqual(preserved[0]["reason"], "unsupported_linkedit_layout")
        self.assertEqual(preserved[0]["before"], preserved[0]["after_strip"])
        self.assertEqual(len(report["stripped_files"]), 1)
        signed = [command[-1] for command in self.commands if command[0] == "codesign" and "--sign" in command]
        self.assertTrue(any(path.endswith("/Frameworks/Avfilter.framework") for path in signed))
        self.assertTrue(any("--verify" in command and "--strict" in command for command in self.commands))
        with zipfile.ZipFile(output) as archive:
            self.assertIsNone(archive.testzip())
            self.assertEqual(archive.read("Payload/Runner.app/Frameworks/Avfilter.framework/Avfilter"), original)
        self.assertEqual(self.vendor.read_bytes(), original)
        self.assertEqual(report["sha256"], package_ios.sha256(output))

    def test_unexpected_strip_error_is_fatal_and_preserves_input(self):
        self.rejected_binary = "Avfilter"
        self.rejection = "strip: permission denied"
        original = self.vendor.read_bytes()
        filetypes, tools = self.patches()
        with filetypes, tools, self.assertRaises(subprocess.CalledProcessError):
            package_ios.strip_code(self.app)
        self.assertEqual(self.vendor.read_bytes(), original)
        self.assertFalse(any(command[0] == "codesign" for command in self.commands))

    def test_layout_rejection_is_fatal_for_runner_and_core_frameworks(self):
        for name in ["Runner", "App", "Flutter"]:
            with self.subTest(name=name):
                if name != "Runner":
                    core = self.app / f"Frameworks/{name}.framework/{name}"
                    core.parent.mkdir(parents=True, exist_ok=True)
                    core.write_bytes(b"original-core")
                self.rejected_binary = name
                filetypes, tools = self.patches()
                with filetypes, tools, self.assertRaises(subprocess.CalledProcessError):
                    package_ios.strip_code(self.app)

    def test_strict_signature_verification_failure_is_fatal(self):
        self.rejected_binary = "Avfilter"
        self.reject_signature = True
        with self.assertRaises(subprocess.CalledProcessError):
            self.package()
        self.assertFalse((self.directory / "release.ipa").exists())

    def test_invalid_zip_is_fatal(self):
        self.invalid_zip = True
        with self.assertRaises(zipfile.BadZipFile):
            self.package()
        self.assertFalse((self.directory / "release.ipa").exists())


if __name__ == "__main__":
    unittest.main()
