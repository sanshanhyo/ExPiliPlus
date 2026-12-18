"""Build and install the Windows x64 release engine used by this repository.

Run `python lib/scripts/windows_cleartype_engine.py prepare --work-dir C:\\ep-engine` before a release
build, then `... verify --bundle build/windows/x64/runner/Release` afterwards.
The first build requires depot_tools downloads, VS 2022 C++ tools, Windows SDK
Debugging Tools, and substantial disk space (allow about 30 GiB). Debug/profile builds
continue to use Flutter's stock engine.
"""

import argparse
import hashlib
import json
import os
from pathlib import Path
import platform
import re
import shutil
import stat
import subprocess
import sys
import tempfile
import zipfile


REPO = Path(__file__).resolve().parents[2]
FLUTTER_VERSION = "3.47.9"
FLUTTER_REVISION = (REPO / "lib/scripts/flutter_revision").read_text().strip()
ENGINE_REVISION = "89c39edfdfae2949f6806e4a315c0c08522238b7"
DEPOT_REVISION = "6b4124cfaa6b07ec7c2669ea7280ff554468aec8"
PATCH = REPO / "windows/engine/cleartype.patch"
GN_ARGS = [
    "--runtime-mode=release", "--windows-cpu=x64", "--no-lto", "--no-goma",
    "--enable-unittests",
]
ENGINE_FILES = (
    "flutter_windows.dll", "flutter_windows.dll.exp", "flutter_windows.dll.lib",
    "flutter_windows.dll.pdb", "flutter_export.h", "flutter_windows.h",
    "flutter_messenger.h", "flutter_plugin_registrar.h",
    "flutter_texture_registrar.h", "gen_snapshot.exe", "LICENSE.windows_flutter.md",
)
ARCHIVE_NAME = "windows-x64-flutter.zip"
TEST_REPORT = "cleartype-tests.json"
TEST_FILTER = "SkiaParagraphBuilderTests.ClearType*"


def stream_sha256(stream):
    digest = hashlib.sha256()
    for chunk in iter(lambda: stream.read(1024 * 1024), b""):
        digest.update(chunk)
    return digest.hexdigest()


def sha256(path):
    with Path(path).open("rb") as stream:
        return stream_sha256(stream)


def identity():
    pubspec = (REPO / "pubspec.yaml").read_text(encoding="utf-8")
    if not re.search(rf"^  flutter: {re.escape(FLUTTER_VERSION)}\s*$", pubspec, re.M):
        raise ValueError("Update the ClearType engine pin when changing Flutter.")
    return {
        "flutter_version": FLUTTER_VERSION,
        "flutter_revision": FLUTTER_REVISION,
        "engine_revision": ENGINE_REVISION,
        "depot_revision": DEPOT_REVISION,
        "patch_sha256": sha256(PATCH),
        "builder_sha256": sha256(__file__),
        "gn_args": GN_ARGS,
    }


def cache_key():
    digest = hashlib.sha256(json.dumps(identity(), sort_keys=True).encode()).hexdigest()
    return f"windows-cleartype-{FLUTTER_REVISION}-{digest}"


def run(args, cwd=None, env=None, capture=False):
    args = [str(arg) for arg in args]
    if args[0].lower().endswith((".bat", ".cmd")):
        # cmd.exe parses its /c tail itself. Passing that tail as a list item
        # would apply CRT backslash quoting and break SDK paths with spaces.
        command = f'"{args[0]}" {subprocess.list2cmdline(args[1:])}'
        args = f'{subprocess.list2cmdline([os.environ["COMSPEC"]])} /d /s /c "{command}"'
    result = subprocess.run(
        args, cwd=cwd, env=env, check=True, text=True, capture_output=capture,
    )
    return result.stdout.strip() if capture else None


def sdk_root():
    executable = shutil.which("flutter")
    if executable is None:
        raise ValueError("flutter must be available on PATH.")
    sdk = Path(executable).resolve().parents[1]
    revision = run(["git", "-C", sdk, "rev-parse", "HEAD"], capture=True)
    engine = (sdk / "bin/internal/engine.version").read_text().strip()
    if revision != FLUTTER_REVISION or engine != ENGINE_REVISION:
        raise ValueError(f"ClearType requires the pinned Flutter {FLUTTER_VERSION} SDK.")
    return sdk


def validate_tests(report_path):
    report = json.loads(report_path.read_text())
    tests = [test for suite in report["testsuites"] for test in suite["testsuite"]]
    if not tests or len(tests) != int(report["tests"]):
        raise ValueError("ClearType engine tests did not select any test cases.")
    if any(test.get("status") != "RUN" or test.get("result") != "COMPLETED"
           or test.get("failures") for test in tests):
        raise ValueError("ClearType engine tests failed or skipped a test case.")


def build_archive(cache, work_dir):
    work_dir.mkdir(parents=True, exist_ok=True)
    free_gib = shutil.disk_usage(work_dir).free / 1024**3
    print(f"Engine work drive has {free_gib:.1f} GiB free; allow about 30 GiB for a cold build.", flush=True)
    env = os.environ.copy()
    env.update(DEPOT_TOOLS_WIN_TOOLCHAIN="0", DEPOT_TOOLS_UPDATE="0")
    vswhere = Path(env["PROGRAMFILES(X86)"]) / "Microsoft Visual Studio/Installer/vswhere.exe"
    visual_studio = run([
        vswhere, "-latest", "-products", "*", "-version", "[17.0,18.0)",
        "-requires", "Microsoft.VisualStudio.Component.VC.Tools.x86.x64",
        "-property", "installationPath",
    ], capture=True)
    if not visual_studio:
        raise ValueError("Install the Visual Studio 2022 C++ desktop tools.")
    for required in ("VC/Auxiliary/Build/vcvarsall.bat", "DIA SDK/bin/amd64/msdia140.dll"):
        if not (Path(visual_studio) / required).is_file():
            raise ValueError(f"Visual Studio 2022 is missing {required}.")
    env.update(GYP_MSVS_OVERRIDE_PATH=visual_studio, GYP_MSVS_VERSION="2022")
    windows_sdk = Path(env.get("WINDOWSSDKDIR", str(Path(env["PROGRAMFILES(X86)"]) / "Windows Kits/10")))
    for required in (
        "Include/10.0.22621.0/um/Windows.h",
        "Lib/10.0.22621.0/um/x64/User32.lib",
        "Debuggers/x64/dbghelp.dll",
    ):
        if not (windows_sdk / required).is_file():
            raise ValueError(f"Install Windows SDK 10.0.22621.0 and Debugging Tools; missing {required}.")
    env["WINDOWSSDKDIR"] = str(windows_sdk)
    run([Path(visual_studio) / "VC/Auxiliary/Build/vcvarsall.bat", "amd64", "10.0.22621.0"],
        env=env)
    # Apply long-path support to the dependency checkouts without changing
    # the user's global Git configuration.
    config_index = int(env.get("GIT_CONFIG_COUNT", "0"))
    env.update({
        "GIT_CONFIG_COUNT": str(config_index + 1),
        f"GIT_CONFIG_KEY_{config_index}": "core.longpaths",
        f"GIT_CONFIG_VALUE_{config_index}": "true",
    })
    scratch = Path(tempfile.mkdtemp(prefix="cleartype-", dir=work_dir))
    source = scratch / "flutter"
    depot = scratch / "depot_tools"
    env["PATH"] = os.pathsep.join([str(depot), str(source / "third_party/ninja"), env["PATH"]])
    print(f"Building pinned Flutter engine in {scratch}", flush=True)
    try:
        for checkout, url, revision in [
            (depot, "https://chromium.googlesource.com/chromium/tools/depot_tools.git", DEPOT_REVISION),
            (source, "https://github.com/flutter/flutter.git", FLUTTER_REVISION),
        ]:
            run(["git", "init", checkout])
            run(["git", "-C", checkout, "config", "core.longpaths", "true"])
            run(["git", "-C", checkout, "remote", "add", "origin", url])
            run(["git", "-C", checkout, "fetch", "--depth=1", "origin", revision])
            run(["git", "-C", checkout, "checkout", "--detach", "FETCH_HEAD"])
        # Pinning depot_tools disables its automatic update/bootstrap. Generate
        # its Windows Git/Python wrappers explicitly before GN needs git.bat.
        run([depot / "bootstrap/win_tools.bat"], cwd=depot, env=env)
        for wrapper in ("git.bat", "python3.bat", "vpython3.bat"):
            run([depot / wrapper, "--version"], cwd=depot, env=env)
        # Use the monorepo layout and DEPS pinned by this Flutter release.
        gclient = {
            "name": ".", "url": "https://github.com/flutter/flutter.git",
            "managed": False, "deps_file": "DEPS", "custom_deps": {},
            "custom_vars": {"download_android_deps": False, "download_jdk": False,
                            "setup_githooks": False},
        }
        (source / ".gclient").write_text(f"solutions = [{gclient!r}]\n", encoding="utf-8")
        run([depot / "gclient.bat", "sync", "--no-history", "--jobs=2"], cwd=source, env=env)
        run(["git", "apply", "--check", PATCH], cwd=source)
        run(["git", "apply", PATCH], cwd=source)
        engine_src = source / "engine/src"
        run([sys.executable, engine_src / "flutter/tools/gn", *GN_ARGS], cwd=engine_src, env=env)
        run([
            source / "third_party/ninja/ninja.exe", "-C", "out/host_release", "-j2",
            "flutter/build/archives:windows_flutter", "flutter/txt:txt_unittests",
        ], cwd=engine_src, env=env)
        test_report = scratch / TEST_REPORT
        run([
            engine_src / "out/host_release/txt_unittests.exe",
            f"--gtest_filter={TEST_FILTER}", f"--gtest_output=json:{test_report}",
        ], cwd=engine_src / "out/host_release", env=env)
        validate_tests(test_report)
        archive = engine_src / "out/host_release/zip_archives/windows-x64-release" / ARCHIVE_NAME
        cache.mkdir(parents=True, exist_ok=True)
        shutil.copy2(archive, cache / ARCHIVE_NAME)
        shutil.copy2(test_report, cache / TEST_REPORT)
        manifest = identity()
        manifest["archive_sha256"] = sha256(cache / ARCHIVE_NAME)
        manifest["test_report_sha256"] = sha256(cache / TEST_REPORT)
        (cache / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n")
    finally:
        # Only remove the temporary checkout allocated by this invocation.
        def remove_readonly(function, path, _):
            os.chmod(path, stat.S_IWRITE)
            function(path)
        shutil.rmtree(scratch, onerror=remove_readonly)


def validate_archive(cache):
    manifest = json.loads((cache / "manifest.json").read_text())
    archive_hash = manifest.pop("archive_sha256")
    report_hash = manifest.pop("test_report_sha256")
    if (manifest != identity() or sha256(cache / ARCHIVE_NAME) != archive_hash
            or sha256(cache / TEST_REPORT) != report_hash):
        raise ValueError("ClearType engine cache does not match its source and patch.")
    validate_tests(cache / TEST_REPORT)
    with zipfile.ZipFile(cache / ARCHIVE_NAME) as archive:
        if set(archive.namelist()) != set(ENGINE_FILES):
            raise ValueError("Unexpected Windows engine archive contents.")
        if archive.testzip() is not None:
            raise ValueError("Corrupt Windows engine archive.")
    return archive_hash


def prepare(args):
    sdk = sdk_root()
    cache = args.cache_dir.resolve() / cache_key()
    if not (cache / "manifest.json").is_file():
        build_archive(cache, args.work_dir.resolve())
    archive_hash = validate_archive(cache)
    # Complete all stock downloads/stamps before replacing release artifacts.
    run([sdk / "bin/flutter.bat", "precache", "--windows"])
    destination = sdk / "bin/cache/artifacts/engine/windows-x64-release"
    with zipfile.ZipFile(cache / ARCHIVE_NAME) as archive:
        archive.extractall(destination)
    print(f"Installed ClearType release engine {archive_hash}", flush=True)


def verify(args):
    sdk = sdk_root()
    cache = args.cache_dir.resolve() / cache_key()
    validate_archive(cache)
    destination = sdk / "bin/cache/artifacts/engine/windows-x64-release"
    with zipfile.ZipFile(cache / ARCHIVE_NAME) as archive:
        for filename in ENGINE_FILES:
            with archive.open(filename) as stream:
                expected = stream_sha256(stream)
            if sha256(destination / filename) != expected:
                raise ValueError(f"Flutter replaced the ClearType engine file {filename}.")
        with archive.open("flutter_windows.dll") as stream:
            runtime_hash = stream_sha256(stream)
    if sha256(args.bundle / "flutter_windows.dll") != runtime_hash:
        raise ValueError("Packaged app does not contain the ClearType engine DLL.")
    print(f"Verified packaged ClearType DLL {runtime_hash}", flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("command", choices=["cache-key", "prepare", "verify"])
    parser.add_argument("--cache-dir", type=Path, default=REPO / "build/windows-engine-cache")
    parser.add_argument("--work-dir", type=Path, default=Path(tempfile.gettempdir()) / "ep-engine")
    parser.add_argument("--bundle", type=Path, default=REPO / "build/windows/x64/runner/Release")
    args = parser.parse_args()
    if args.command == "cache-key":
        print(cache_key())
        return
    if os.name != "nt" or platform.machine().lower() not in ("amd64", "x86_64"):
        raise ValueError("The ClearType engine builder requires Windows x64.")
    if args.command == "prepare":
        prepare(args)
    else:
        verify(args)


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, KeyError, subprocess.CalledProcessError, zipfile.BadZipFile) as error:
        print(f"ClearType engine error: {error}", file=sys.stderr)
        sys.exit(1)
