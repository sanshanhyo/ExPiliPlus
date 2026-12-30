#!/usr/bin/env python3
"""Rebuild and validate the Android event-loop shim bundled with GIF libmpv."""

import argparse
import hashlib
import os
from pathlib import Path
import re
import struct
import subprocess
import sys
import tempfile
import zipfile


ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "third_party/android-media-kit-event-loop"
NDK_VERSION = "28.2.13676358"
ABIS = {
    "arm64-v8a": ("aarch64-linux-android", 183),
    "armeabi-v7a": ("armv7a-linux-androideabi", 40),
    "x86_64": ("x86_64-linux-android", 62),
}
LIBRARY = "libmedia_kit_native_event_loop.so"
REQUIRED_SYMBOLS = {
    "MediaKitEventLoopHandlerInitialize",
    "MediaKitEventLoopHandlerCallback",
}


def digest(data):
    return hashlib.sha256(data).hexdigest()


def source_digest():
    result = hashlib.sha256()
    for path in sorted((SOURCE / "src").rglob("*")):
        if path.is_file():
            result.update(path.relative_to(SOURCE).as_posix().encode())
            result.update(path.read_bytes())
    return result.hexdigest()


def locked_commit():
    commit = (SOURCE / "SOURCE_COMMIT").read_text().strip()
    lock = (ROOT / "pubspec.lock").read_text()
    for package in ("media_kit", "media_kit_native_event_loop"):
        block = re.search(rf"^  {package}:\n(.*?)(?=^  \w|\Z)", lock, re.M | re.S)
        if block is None:
            raise ValueError(f"Missing {package} in pubspec.lock")
        details = block[1]
        if not re.search(r"^    source: path$", details, re.M) or not re.search(
            rf'^      path: "?third_party/{package}"?$', details, re.M
        ):
            raise ValueError(f"{package} must use the approved vendored package path")
        resolved = (ROOT / "third_party" / package / "SOURCE_COMMIT").read_text().strip()
        if resolved != commit:
            raise ValueError(f"{package} lock differs from the vendored event-loop source")
    return commit


def elf_exports(data, abi, required=REQUIRED_SYMBOLS):
    if data[:4] != b"\x7fELF" or data[5] != 1:
        raise ValueError(f"{abi}: expected a little-endian ELF library")
    if struct.unpack_from("<H", data, 18)[0] != ABIS[abi][1]:
        raise ValueError(f"{abi}: incorrect ELF machine")
    is_64 = data[4] == 2
    header_format = "<16sHHIQQQIHHHHHH" if is_64 else "<16sHHIIIIIHHHHHH"
    header = struct.unpack_from(header_format, data)
    section_format = "<IIQQQQIIQQ" if is_64 else "<IIIIIIIIII"
    sections = [
        struct.unpack_from(section_format, data, header[6] + index * header[11])
        for index in range(header[12])
    ]
    exports = set()
    for section in sections:
        if section[1] != 11:  # SHT_DYNSYM
            continue
        strings_section = sections[section[6]]
        strings = data[strings_section[4]:strings_section[4] + strings_section[5]]
        for offset in range(section[4], section[4] + section[5], section[9]):
            if is_64:
                name, info, other, index, _, _ = struct.unpack_from("<IBBHQQ", data, offset)
            else:
                name, _, _, info, other, index = struct.unpack_from("<IIIBBH", data, offset)
            if index != 0 and info >> 4 in (1, 2) and other & 3 in (0, 3):
                end = strings.find(b"\0", name)
                exports.add(strings[name:end].decode("ascii"))
    missing = required - exports
    if missing:
        raise ValueError(f"{abi}: missing exported symbols {sorted(missing)}")
    program_format = "<IIQQQQQQ" if is_64 else "<IIIIIIII"
    for index in range(header[10]):
        program = struct.unpack_from(program_format, data, header[5] + index * header[9])
        if program[0] == 1 and program[7] < 16384:  # PT_LOAD
            raise ValueError(f"{abi}: ELF load alignment is below 16 KiB")
    return sorted(required)


def verify_archive(path, abis):
    with zipfile.ZipFile(path) as archive:
        names = archive.namelist()
        if len(names) != len(set(names)):
            raise ValueError(f"Duplicate ZIP entries in {path}")
        for abi in abis:
            prefix = f"lib/{abi}/"
            shim = archive.read(prefix + LIBRARY)
            symbols = elf_exports(shim, abi)
            elf_exports(archive.read(prefix + "libmediakitandroidhelper.so"), abi, {
                "MediaKitAndroidHelperGetJavaVM", "MediaKitAndroidHelperOpenFileDescriptor",
                "Java_com_alexmercerind_mediakitandroidhelper_MediaKitAndroidHelper_setApplicationContextNative",
            })
            mpv = archive.read(prefix + "libmpv.so")
            for symbol in (b"ff_gif_encoder", b"ff_gif_muxer"):
                if symbol not in mpv:
                    raise ValueError(f"{abi}: GIF symbol {symbol!r} missing from {path}")
            if any(value in mpv for value in (b"ff_libx264", b"--enable-libx264", b"libx264-lossless")):
                raise ValueError(f"{abi}: x264 found in GIF-only libmpv")
            print(f"verified {path.name} {abi} exports={','.join(symbols)} gif=enabled")


def rebuild(artifacts, ndk, commit):
    properties = (ndk / "source.properties").read_text()
    if not re.search(rf"Pkg.Revision\s*=\s*{re.escape(NDK_VERSION)}\s*$", properties, re.M):
        raise ValueError(f"Rebuild requires Android NDK {NDK_VERSION}")
    host = "darwin-x86_64" if sys.platform == "darwin" else "linux-x86_64"
    toolchain = ndk / "toolchains/llvm/prebuilt" / host / "bin"
    with tempfile.TemporaryDirectory(prefix="media-kit-event-loop-") as temporary:
        for abi, (target, _) in ABIS.items():
            library = Path(temporary) / abi / LIBRARY
            library.parent.mkdir()
            subprocess.run([
                str(toolchain / f"{target}21-clang++"),
                "-std=c++17", "-O2", "-DNDEBUG", "-fPIC", "-shared",
                "-fvisibility=hidden", "-fno-exceptions", "-fno-rtti", "-nostdlib++",
                "-Wl,--no-undefined", "-Wl,--build-id=sha1",
                "-Wl,-z,max-page-size=16384", "-Wl,-z,common-page-size=16384",
                f"-Wl,-soname,{LIBRARY}",
                str(SOURCE / "src/media_kit_native_event_loop.cc"), "-o", str(library),
            ], check=True)
            subprocess.run([str(toolchain / "llvm-strip"), "--strip-unneeded", str(library)], check=True)
            replacement = library.read_bytes()
            elf_exports(replacement, abi)
            artifact = artifacts / f"default-{abi}.jar"
            entry = f"lib/{abi}/{LIBRARY}"
            updated = artifact.with_suffix(".jar.tmp")
            try:
                with zipfile.ZipFile(artifact) as original, zipfile.ZipFile(updated, "w") as output:
                    for info in original.infolist():
                        data = original.read(info.filename)
                        if info.filename == entry:
                            data = replacement
                        output.writestr(info, data)
                    if entry not in original.namelist():
                        # Fresh local bundles contain only mpv and its JNI helper.
                        output.writestr(zipfile.ZipInfo(entry), replacement)
                with zipfile.ZipFile(artifact) as original, zipfile.ZipFile(updated) as output:
                    if set(original.namelist()) | {entry} != set(output.namelist()):
                        raise ValueError(f"JAR entry list changed for {abi}")
                    for name in original.namelist():
                        if name != entry and original.read(name) != output.read(name):
                            raise ValueError(f"Unexpected JAR entry change: {name}")
                verify_archive(updated, [abi])
                updated.replace(artifact)
            finally:
                updated.unlink(missing_ok=True)
    metadata_path = artifacts / "build-metadata.txt"
    metadata = metadata_path.read_text().splitlines()
    metadata = [line for line in metadata if not line.startswith(("event_loop_", "default-"))]
    metadata += [
        f"event_loop_source_commit={commit}",
        f"event_loop_source_sha256={source_digest()}",
        f"event_loop_ndk={NDK_VERSION}",
        "event_loop_android_api=21",
        "event_loop_build=python3 lib/scripts/android_media_kit_native.py --rebuild",
    ]
    for abi in ABIS:
        artifact = artifacts / f"default-{abi}.jar"
        metadata.append(f"{artifact.name} {digest(artifact.read_bytes())} {artifact.stat().st_size} bytes")
    metadata_path.write_text("\n".join(metadata) + "\n")
    license_path = artifacts / "licenses/android-media-kit-event-loop/LICENSE"
    license_path.parent.mkdir(parents=True, exist_ok=True)
    license_path.write_bytes((SOURCE / "LICENSE").read_bytes())
    inventory = artifacts / "licenses.txt"
    inventory_lines = set(inventory.read_text().splitlines())
    inventory_lines.add("android-media-kit-event-loop/LICENSE")
    inventory.write_text("\n".join(sorted(inventory_lines)) + "\n")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--artifacts", type=Path, default=ROOT / "third_party/android-gif-libmpv/artifacts")
    parser.add_argument("--apk", type=Path, action="append", default=[])
    parser.add_argument("--rebuild", action="store_true")
    sdk = os.environ.get("ANDROID_HOME", os.environ.get("ANDROID_SDK_ROOT", str(Path.home() / "Library/Android/sdk")))
    parser.add_argument("--ndk", type=Path, default=Path(sdk) / "ndk" / NDK_VERSION)
    args = parser.parse_args()
    commit = locked_commit()
    if args.rebuild:
        rebuild(args.artifacts, args.ndk, commit)
    metadata = (args.artifacts / "build-metadata.txt").read_text()
    if f"event_loop_source_commit={commit}\n" not in metadata:
        raise ValueError("Artifact event-loop source differs from pubspec.lock; rebuild the JARs")
    if f"event_loop_source_sha256={source_digest()}\n" not in metadata:
        raise ValueError("Artifact event-loop source files changed; rebuild the JARs")
    for abi in ABIS:
        artifact = args.artifacts / f"default-{abi}.jar"
        expected = f"{artifact.name} {digest(artifact.read_bytes())} {artifact.stat().st_size} bytes"
        if expected not in metadata.splitlines():
            raise ValueError(f"Artifact hash differs from build metadata: {artifact}")
        verify_archive(artifact, [abi])
    for apk in args.apk:
        with zipfile.ZipFile(apk) as archive:
            abis = sorted({
                name.split("/")[1] for name in archive.namelist()
                if name.startswith("lib/") and name.endswith(".so")
            })
            if not abis or set(abis) - ABIS.keys():
                raise ValueError(f"Unexpected APK ABIs: {abis}")
            for abi in abis:
                with zipfile.ZipFile(args.artifacts / f"default-{abi}.jar") as artifact:
                    for name in artifact.namelist():
                        if name.startswith("lib/") and name.endswith(".so"):
                            if artifact.read(name) != archive.read(name):
                                raise ValueError(f"Packaged library differs from its approved JAR: {name}")
        verify_archive(apk, abis)


if __name__ == "__main__":
    try:
        main()
    except (ValueError, OSError, KeyError, struct.error, subprocess.CalledProcessError) as error:
        sys.exit(f"Android media_kit validation failed: {error}")
