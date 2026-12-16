#!/usr/bin/env python3
"""Build the pinned CPU-only ONNX Runtime with Nano's required operator kernels."""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import platform
import plistlib
import shutil
import subprocess
import sys

SCRIPT_DIR = Path(__file__).resolve().parent
REPOSITORY = SCRIPT_DIR.parents[1]
CACHE = REPOSITORY / "build" / "ort-reduced"
SOURCE = CACHE / "source"
SOURCE_SPEC = json.loads((SCRIPT_DIR / "source.json").read_text())
CONFIG = SCRIPT_DIR / "nano.required_operators.config"
BUILD_KIND = "expiliplus-nano-reduced-onnx-v1"


def run(arguments, **kwargs):
    print("+", " ".join(str(value) for value in arguments), flush=True)
    return subprocess.run([str(value) for value in arguments], check=True, **kwargs)


def output(arguments):
    return subprocess.check_output([str(value) for value in arguments], text=True).strip()


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def toolchain():
    return {
        "xcode": output(["xcodebuild", "-version"]),
        "clang": output(["xcrun", "clang", "--version"]).splitlines()[0],
        "host_architecture": platform.machine(),
        "sdk_versions": {
            sdk: output(["xcrun", "--sdk", sdk, "--show-sdk-version"])
            for sdk in ("iphoneos", "iphonesimulator", "macosx")
        },
    }


def inputs():
    return {
        path.name: digest(path)
        for path in sorted(SCRIPT_DIR.iterdir())
        if path.is_file()
    }


def expected_slices(args):
    if args.platform == "macos":
        return ["macos-arm64"]
    return {
        "device": ["ios-arm64"],
        "simulator": ["ios-arm64_x86_64-simulator"],
        "all": ["ios-arm64", "ios-arm64_x86_64-simulator"],
    }[args.slices]


def verify(stage, args, fingerprint):
    stage = stage.resolve()
    try:
        manifest = json.loads((stage / "manifest.json").read_text())
        if not isinstance(manifest, dict) or not isinstance(manifest.get("files"), dict):
            return False
        if manifest["kind"] != BUILD_KIND or manifest["platform"] != args.platform:
            return False
        if manifest["source_commit"] != SOURCE_SPEC["commit"]:
            return False
        if manifest["inputs"] != fingerprint["inputs"] or manifest["toolchain"] != fingerprint["toolchain"]:
            return False
        if not set(expected_slices(args)).issubset(manifest["slices"]):
            return False
        actual_files = {
            str(path.relative_to(stage))
            for path in stage.rglob("*") if path.is_file() and path != stage / "manifest.json"
        }
        if actual_files != set(manifest["files"]):
            return False
        for relative, expected in manifest["files"].items():
            if Path(relative).is_absolute() or ".." in Path(relative).parts:
                return False
            path = stage / relative
            if not path.is_file() or not path.resolve().is_relative_to(stage):
                return False
            if digest(path) != expected:
                return False
        framework = stage / "onnxruntime.xcframework"
        info = plistlib.loads((framework / "Info.plist").read_bytes())
        libraries = info["AvailableLibraries"]
        available = {library["LibraryIdentifier"]: library for library in libraries}
        if len(available) != len(libraries):
            return False
        metadata = {
            "ios-arm64": ("ios", {"arm64"}, None),
            "ios-arm64_x86_64-simulator": ("ios", {"arm64", "x86_64"}, "simulator"),
            "macos-arm64": ("macos", {"arm64"}, None),
        }
        for identifier in expected_slices(args):
            library = available.get(identifier)
            if library is None:
                return False
            system, architectures, variant = metadata[identifier]
            if (library["SupportedPlatform"] != system
                    or set(library["SupportedArchitectures"]) != architectures
                    or library.get("SupportedPlatformVariant") != variant
                    or library["LibraryPath"] != "onnxruntime.framework"):
                return False
            if not (framework / identifier / "onnxruntime.framework/onnxruntime").is_file():
                return False
        return True
    except (OSError, KeyError, ValueError, TypeError):
        return False


def build_environment():
    environment_dir = CACHE / "python"
    python = environment_dir / "bin" / "python"
    requirement_hash = digest(SCRIPT_DIR / "requirements-build.txt")
    stamp = environment_dir / "requirements.sha256"
    if not python.exists():
        run([sys.executable, "-m", "venv", environment_dir])
    if not stamp.exists() or stamp.read_text().strip() != requirement_hash:
        run([
            python, "-m", "pip", "install", "--disable-pip-version-check",
            "--require-hashes", "--only-binary=:all:",
            "-r", SCRIPT_DIR / "requirements-build.txt",
        ])
        stamp.write_text(requirement_hash + "\n")
    environment = dict(os.environ)
    environment["PATH"] = str(environment_dir / "bin") + os.pathsep + environment.get("PATH", "")
    return python, environment


def fetch_checkout(directory, repository, commit):
    if not (directory / ".git").is_dir():
        if directory.exists() and any(directory.iterdir()):
            raise RuntimeError("The source cache is nonempty and is not this builder's Git checkout.")
        directory.mkdir(parents=True, exist_ok=True)
        run(["git", "init", "-q", directory])
        run(["git", "-C", directory, "remote", "add", "origin", repository])
    head = subprocess.run(["git", "-C", str(directory), "rev-parse", "HEAD"], capture_output=True, text=True)
    if head.returncode != 0 or head.stdout.strip() != commit:
        if output(["git", "-C", directory, "status", "--porcelain"]):
            raise RuntimeError("Refusing to replace a modified source cache.")
        run(["git", "-C", directory, "fetch", "--depth", "1", "origin", commit])
        run(["git", "-C", directory, "checkout", "--detach", commit])
    if output(["git", "-C", directory, "rev-parse", "HEAD"]) != commit:
        raise RuntimeError("Source commit mismatch.")
    if output(["git", "-C", directory, "status", "--porcelain", "--untracked-files=normal"]):
        raise RuntimeError("Refusing a modified source tree.")


def fetch_source():
    fetch_checkout(SOURCE, SOURCE_SPEC["source_mirror"], SOURCE_SPEC["commit"])
    if (SOURCE / "VERSION_NUMBER").read_text().strip() != SOURCE_SPEC["version"]:
        raise RuntimeError("Source version mismatch.")
    eigen = SOURCE_SPEC["eigen"]
    fetch_checkout(CACHE / "eigen", eigen["repository"], eigen["commit"])


def settings(args):
    architectures = {"macosx": ["arm64"]}
    if args.platform == "ios":
        architectures = {}
        if args.slices in ("device", "all"):
            architectures["iphoneos"] = ["arm64"]
        if args.slices in ("simulator", "all"):
            architectures["iphonesimulator"] = ["arm64", "x86_64"]
    base = [
        "--use_xcode", "--build_apple_framework", "--skip_tests", "--skip_submodule_sync",
        "--disable_ml_ops", "--disable_rtti", "--compile_no_warning_as_error",
        "--parallel=" + str(args.jobs),
        "--use_preinstalled_eigen", "--eigen_path=" + str(CACHE / "eigen"),
        "--cmake_extra_defines", "onnxruntime_BUILD_UNIT_TESTS=OFF",
        "onnxruntime_USE_COREML=OFF", "onnxruntime_USE_XNNPACK=OFF",
        "onnxruntime_DISABLE_EXCEPTIONS=OFF", "onnxruntime_MINIMAL_BUILD=OFF",
    ]
    parameters = {"base": base}
    for sdk in architectures:
        parameters[sdk] = [
            "--macos=MacOSX" if sdk == "macosx" else "--ios",
            "--apple_deploy_target=14.0" if sdk == "macosx" else "--apple_deploy_target=15.0",
        ]
    return {"build_osx_archs": architectures, "build_params": parameters}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--platform", choices=("ios", "macos"), default="ios")
    parser.add_argument("--slices", choices=("device", "simulator", "all"), default="all")
    parser.add_argument("--output-dir", type=Path, required=True)
    parser.add_argument("--verify-only", action="store_true")
    parser.add_argument("--jobs", type=int, default=int(os.environ.get("ORT_REDUCED_JOBS", "2")))
    args = parser.parse_args()
    if sys.platform != "darwin":
        parser.error("Apple framework builds require macOS.")
    if args.jobs < 1:
        parser.error("--jobs must be positive.")
    stage = args.output_dir.resolve()
    fingerprint = {"inputs": inputs(), "toolchain": toolchain()}
    if verify(stage, args, fingerprint):
        print("Verified Nano operator-reduced runtime cache.")
        return
    if args.verify_only:
        raise SystemExit("The operator-reduced runtime cache is missing or does not match this build.")
    if stage.exists() and any(stage.iterdir()):
        try:
            owned = json.loads((stage / "manifest.json").read_text())["kind"] == BUILD_KIND
        except (OSError, ValueError, KeyError, TypeError):
            owned = False
        if not owned:
            raise RuntimeError("Refusing to replace an unrecognized runtime output directory.")
    CACHE.mkdir(parents=True, exist_ok=True)
    fetch_source()
    python, environment = build_environment()
    suffix = args.platform + ("-" + args.slices if args.platform == "ios" else "")
    build_root = CACHE / suffix
    build_root.mkdir(parents=True, exist_ok=True)
    settings_file = build_root / "build-settings.json"
    settings_file.write_text(json.dumps(settings(args), indent=2) + "\n")
    run([
        python, SOURCE / "tools/ci_build/github/apple/build_apple_framework.py",
        "--build_dir", build_root, "--config", "MinSizeRel",
        "--include_ops_by_config", CONFIG, settings_file,
    ], env=environment)
    staging = stage.parent / (stage.name + ".staging-" + str(os.getpid()))
    if staging.exists():
        raise RuntimeError("Unexpected existing staging directory.")
    staging.mkdir(parents=True)
    shutil.copytree(build_root / "framework_out/onnxruntime.xcframework", staging / "onnxruntime.xcframework", symlinks=True)
    for name in ("LICENSE", "ThirdPartyNotices.txt"):
        shutil.copy2(SOURCE / name, staging / name)
    manifest = {
        "kind": BUILD_KIND, "platform": args.platform,
        "version": SOURCE_SPEC["version"], "source_commit": SOURCE_SPEC["commit"],
        "slices": expected_slices(args), "inputs": fingerprint["inputs"],
        "toolchain": fingerprint["toolchain"],
        "policy": "CPU MLAS, ONNX loader and optimizations retained; Nano kernel allowlist; exceptions enabled",
        "files": {
            str(path.relative_to(staging)): digest(path)
            for path in sorted(staging.rglob("*")) if path.is_file()
        },
    }
    (staging / "manifest.json").write_text(json.dumps(manifest, indent=2, sort_keys=True) + "\n")
    if not verify(staging, args, fingerprint):
        raise RuntimeError("The generated runtime failed validation.")
    if stage.exists():
        shutil.rmtree(stage)
    staging.rename(stage)
    print("Built and verified Nano operator-reduced runtime:", stage)


if __name__ == "__main__":
    main()
