"""Ensure native app targets build the same restricted interpreter as the SDK."""

from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]
NATIVE = ROOT / "packages/yuri_runtime_native"


class LuaNativePackage(unittest.TestCase):
    def test_ios_xcode_sources_match_shared_allowlist(self):
        # Xcode's explicit PBX entries are the only native build that can't use
        # the same text manifest as CMake and the macOS helper.
        allowed = (NATIVE / "sources.txt").read_text().splitlines()
        self.assertEqual(len(allowed), len(set(allowed)))
        expected = {NATIVE / "vendor" / f for f in allowed}
        self.assertEqual(expected, set((NATIVE / "vendor").glob("*.c")))
        self.assertTrue(set(allowed).isdisjoint({
            "lua.c", "luac.c", "linit.c", "liolib.c", "loslib.c", "loadlib.c",
            "ldblib.c", "lcorolib.c",
        }))
        expected.add(NATIVE / "native/yuri_lua.c")
        project = (ROOT / "ios/Runner.xcodeproj/project.pbxproj").read_text()
        sources = re.findall(r'path = "([^"]+yuri_runtime_native/[^"]+\.c)"', project)
        self.assertCountEqual(((ROOT / "ios" / s).resolve() for s in sources), expected)
        self.assertEqual(project.count('COMPILER_FLAGS = "$(YURI_LUA_CFLAGS)"'), len(expected))

    def test_platform_bindings(self):
        native_cmake = NATIVE / "native/CMakeLists.txt"
        for path, key in (
            ("android/app/build.gradle.kts", 'path = file("'),
            ("windows/CMakeLists.txt", 'add_subdirectory("'),
        ):
            config = ROOT / path
            entry = next(line.split(key)[1].split('"')[0]
                         for line in config.read_text().splitlines()
                         if "yuri_runtime_native" in line and key in line)
            source = (config.parent / entry).resolve()
            self.assertEqual(source if source.is_file() else source / "CMakeLists.txt",
                             native_cmake)
        helper = "packages/yuri_runtime_native/macos/build.sh"
        for path in ("sdk/lua/build.sh", "tool/dev_macos.py", "tool/check_lua_macos.sh",
                     "macos/Runner.xcodeproj/project.pbxproj"):
            self.assertIn(helper, (ROOT / path).read_text())
        self.assertTrue((ROOT / helper).is_file())

    def test_ios_retains_all_ffi_symbols(self):
        config = (ROOT / "ios/Flutter/YuriLua.xcconfig").read_text()
        runtime = (NATIVE / "lib/limits.dart").read_text()
        retained = re.findall(r'-Wl,-u,_(yuri_lua_\w+)', config)
        symbols = re.findall(r"'(yuri_lua_\w+)'", runtime)
        self.assertEqual(len(symbols), 7)
        self.assertCountEqual(retained, symbols)


if __name__ == "__main__":
    unittest.main()
