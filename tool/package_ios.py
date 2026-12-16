#!/usr/bin/env python3
"""Strip a staged iOS app, re-sign its code, and create a level-9 ZIP IPA."""

import argparse
import hashlib
import json
import os
from pathlib import Path
import plistlib
import shutil
import stat
import struct
import subprocess
import sys
import tempfile
import zipfile


MACHO_MAGICS = {
    b"\xfe\xed\xfa\xce", b"\xce\xfa\xed\xfe",
    b"\xfe\xed\xfa\xcf", b"\xcf\xfa\xed\xfe",
}
FAT_MAGICS = {
    b"\xca\xfe\xba\xbe": ">", b"\xbe\xba\xfe\xca": "<",
    b"\xca\xfe\xba\xbf": ">", b"\xbf\xba\xfe\xca": "<",
}
CODE_CONTAINERS = {".framework", ".app", ".appex", ".xpc", ".bundle"}
UNSUPPORTED_LINKEDIT = "link edit information does not fill the __LINKEDIT segment"


def run(arguments):
    subprocess.run([str(argument) for argument in arguments], check=True)


def sha256(path):
    digest = hashlib.sha256()
    with path.open("rb") as source:
        for block in iter(lambda: source.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def macho_filetypes(path):
    with path.open("rb") as source:
        header = source.read(8)
    magic = header[:4]
    if magic in FAT_MAGICS:
        if len(header) < 8:
            return set()
        architectures = struct.unpack(FAT_MAGICS[magic] + "I", header[4:8])[0]
        if not 1 <= architectures <= 64:
            return set()
    elif magic not in MACHO_MAGICS:
        return set()
    headers = subprocess.check_output(["xcrun", "otool", "-hv", str(path)], text=True)
    filetypes = set()
    for line in headers.splitlines():
        columns = line.split()
        if columns and columns[0] in {"MH_MAGIC", "MH_CIGAM", "MH_MAGIC_64", "MH_CIGAM_64"}:
            filetypes.add(columns[4])
    if not filetypes:
        raise RuntimeError(f"Unable to read the Mach-O file type for {path}.")
    return filetypes


def strip_binary(path, *, allow_layout_fallback):
    # strip can modify its input before reporting an error. Work on a copy so
    # an unsupported vendored layout leaves the original staged binary intact.
    mode = stat.S_IMODE(path.stat().st_mode)
    with tempfile.TemporaryDirectory(prefix="ios-strip-", dir=path.parent) as temporary:
        candidate = Path(temporary) / path.name
        shutil.copy2(path, candidate)
        candidate.chmod(mode | stat.S_IWUSR)
        command = ["xcrun", "strip", "-x", "-S", str(candidate)]
        result = subprocess.run(command, capture_output=True, text=True)
        if result.returncode:
            if (allow_layout_fallback and result.returncode == 1
                    and UNSUPPORTED_LINKEDIT in result.stderr):
                return result.stderr.strip()
            if result.stderr:
                print(result.stderr, file=sys.stderr, end="")
            raise subprocess.CalledProcessError(
                result.returncode, command, output=result.stdout, stderr=result.stderr,
            )
        candidate.chmod(mode)
        candidate.replace(path)
    return None


def strip_code(app):
    with (app / "Info.plist").open("rb") as source:
        executable = app / plistlib.load(source)["CFBundleExecutable"]
    code_objects = {app}
    stripped = []
    preserved_frameworks = []
    for directory, subdirectories, filenames in os.walk(app, followlinks=False):
        parent = Path(directory)
        subdirectories[:] = [name for name in subdirectories if not (parent / name).is_symlink()]
        for name in sorted(filenames):
            path = parent / name
            mode = path.lstat().st_mode
            if not stat.S_ISREG(mode):
                continue
            filetypes = macho_filetypes(path)
            if not filetypes or not filetypes.issubset({"EXECUTE", "DYLIB"}):
                continue
            containers = []
            for ancestor in path.parents:
                if ancestor.suffix in CODE_CONTAINERS:
                    containers.append(ancestor)
                if ancestor == app:
                    break
            framework = next((value for value in containers if value.suffix == ".framework"), None)
            allow_layout_fallback = (
                filetypes == {"DYLIB"} and framework is not None
                and framework.name not in {"App.framework", "Flutter.framework"}
                and framework.is_relative_to(app / "Frameworks")
            )
            before = {"bytes": path.stat().st_size, "sha256": sha256(path)}
            diagnostic = strip_binary(path, allow_layout_fallback=allow_layout_fallback)
            entry = {
                "path": str(path.relative_to(app.parent)),
                "filetypes": sorted(filetypes),
                "before": before,
                "after_strip": {"bytes": path.stat().st_size, "sha256": sha256(path)},
            }
            if diagnostic is None:
                stripped.append(entry)
            else:
                entry["reason"] = "unsupported_linkedit_layout"
                entry["strip_diagnostic"] = diagnostic
                preserved_frameworks.append(entry)
                print(f"Keeping original framework binary after optional strip rejection: {entry['path']}", flush=True)
            code_objects.update(containers)
            if path != executable and not any(container.suffix == ".framework" for container in containers):
                code_objects.add(path)
    if not stripped:
        raise RuntimeError("The staged app contains no executable or dynamic-library Mach-O files.")
    for path in sorted(code_objects, key=lambda value: (-len(value.parts), str(value))):
        run([
            "codesign", "--force", "--sign", "-", "--timestamp=none",
            "--preserve-metadata=identifier,entitlements", path,
        ])
    run(["codesign", "--verify", "--deep", "--strict", "--verbose=2", app])
    return stripped, preserved_frameworks


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--app", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--report", type=Path)
    args = parser.parse_args()
    app = args.app.resolve(strict=True)
    output = args.output.resolve()
    report_path = args.report.resolve() if args.report else None
    if not app.is_dir() or app.suffix != ".app":
        parser.error("--app must identify an existing .app directory.")
    if output.exists() or output.is_relative_to(app):
        parser.error("--output must be a new file outside the input app.")
    if report_path and (report_path == output or report_path.is_relative_to(app)):
        parser.error("--report must be outside the input app and separate from the IPA.")
    output.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="ios-package-", dir=output.parent) as temporary:
        working = Path(temporary)
        payload = working / "Payload"
        payload.mkdir()
        staged_app = payload / app.name
        run(["ditto", app, staged_app])
        stripped, preserved_frameworks = strip_code(staged_app)
        archive = working / "package.ipa"
        run([
            "ditto", "-c", "-k", "--sequesterRsrc", "--keepParent",
            "--zlibCompressionLevel", "9", payload, archive,
        ])
        with zipfile.ZipFile(archive) as package:
            if package.testzip() is not None:
                raise RuntimeError("The generated IPA failed its ZIP checksum check.")
            if f"Payload/{app.name}/Info.plist" not in package.namelist():
                raise RuntimeError("The generated IPA is missing its Payload app.")
        size = archive.stat().st_size
        report = {
            "ipa": output.name,
            "bytes": size,
            "sha256": sha256(archive),
            "compression_level": 9,
            "strip_command": ["xcrun", "strip", "-x", "-S"],
            "stripped_files": stripped,
            "preserved_frameworks": preserved_frameworks,
        }
        if report_path:
            report_path.parent.mkdir(parents=True, exist_ok=True)
            report_path.write_text(json.dumps(report, indent=2) + "\n")
        print(json.dumps(report, indent=2), flush=True)
        archive.replace(output)


if __name__ == "__main__":
    main()
