"""Offline checks for Yuri's local media_kit native sources."""

from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "lib/scripts"))
import android_media_kit_native as native


class PlayerSources(unittest.TestCase):
    def test_matching_native_source(self):
        self.assertEqual(native.locked_commit(), (native.SOURCE / "SOURCE_COMMIT").read_text().strip())
        for filename in ("media_kit_native_event_loop.cc", "media_kit_native_event_loop.h", "dart_api_types.h"):
            self.assertEqual((native.SOURCE / "src" / filename).read_bytes(),
                             (ROOT / "third_party/media_kit_native_event_loop/src" / filename).read_bytes())

    def test_unapproved_package_paths_are_rejected(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            for name in ("media_kit", "media_kit_native_event_loop"):
                dest = root / "third_party" / name
                dest.mkdir(parents=True)
                shutil.copy(native.SOURCE / "SOURCE_COMMIT", dest)
            lock = (ROOT / "pubspec.lock").read_text()
            for name in ("media_kit", "media_kit_native_event_loop"):
                (root / "pubspec.lock").write_text(lock.replace(f"third_party/{name}", f"local/{name}"))
                with patch.object(native, "ROOT", root), self.assertRaisesRegex(ValueError, "approved"):
                    native.locked_commit()

    def test_local_recipe_applies_gif_only(self):
        base = ROOT / "third_party/android-gif-libmpv"
        with tempfile.TemporaryDirectory() as temp:
            shutil.copytree(base / "recipe", temp, dirs_exist_ok=True)
            subprocess.run(["git", "apply", str(base / "enable-gif.patch")], cwd=temp, check=True)
            flags = (Path(temp) / "buildscripts/flavors/default.sh").read_text()
            for flag in ("--enable-encoder=gif", "--enable-muxer=gif", "--disable-gpl", "--disable-nonfree"):
                self.assertIn(flag, flags)
            self.assertNotIn("--enable-libx264", flags)


if __name__ == "__main__":
    unittest.main()
