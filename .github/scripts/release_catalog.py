"""Prepare update.json and legacy release notes from locally built packages."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import shutil

ROOT = Path(__file__).resolve().parents[2]
REPOSITORY = "sanshanhyo/ExPiliPlus"
# Preserve the platform substrings/extensions matched by v1.0.3's onDownload.
PACKAGES = {
    "android": {f"android_{{}}_{abi}.apk": abi for abi in ("arm64-v8a", "armeabi-v7a", "x86_64")},
    "ios": {"ios_{}.ipa": "arm64"},
    "macos": {"macos_{}.dmg": "universal"},
    "windows": {"windows_{}_x64_setup.exe": "x64", "windows_{}_x64_portable.zip": "x64"},
    "linux": {"linux_{}_amd64." + ext: "x64" for ext in ("deb", "rpm", "tar.gz", "AppImage")},
}


def regular(path, limit=None):
    if (path.is_symlink() or not path.is_file() or path.stat().st_size == 0
            or (limit is not None and path.stat().st_size > limit)):
        raise ValueError(f"Missing, empty, linked or oversized release file: {path}")
    return path


def series_files(root, tag):
    import yaml
    manifest = (root / "pubspec.yaml").read_text(encoding="utf-8")
    match = re.search(r"^version: *(\d+\.\d+\.\d+(?:-[\w.-]+)?)\+([1-9]\d*) *$", manifest, re.M)
    if not match or tag != "v" + match[1]:
        raise ValueError("Release tag must match the pubspec version")
    version, build = match[1], int(match[2])
    series = ".".join(version.split(".")[:2])
    directory = root / "releases" / series
    metadata = yaml.safe_load(regular(directory / "version.yaml", 4096).read_text(encoding="utf-8"))
    if (not isinstance(metadata, dict) or metadata.get("series") != series or
            not isinstance(metadata.get("name"), str) or
            not re.fullmatch(r"[^\x00-\x1f\x7f]{1,64}", metadata["name"].strip()) or
            metadata.get("icon") != "icon.webp"):
        raise ValueError(f"Expected series {series}, a name and icon.webp")
    result = {"schema": 1, "version": version, "build": build, "codename": metadata["name"].strip(),
              "channel": "beta" if "-" in version else "stable"}
    if "theme" in metadata:
        theme = metadata["theme"]
        if (not isinstance(theme, dict) or set(theme) != {"light", "dark"} or
                not all(isinstance(v, str) and re.fullmatch(r"#[a-fA-F0-9]{6}", v)
                        for v in theme.values())):
            raise ValueError("Invalid light/dark theme colors")
        result["theme"] = theme
    icon = regular(directory / "icon.webp", 2 * 1024 * 1024)
    data = icon.read_bytes()
    if (data[:4] != b"RIFF" or data[8:12] != b"WEBP" or len(data) < 30 or
            int.from_bytes(data[4:8], "little") != len(data) - 8):
        raise ValueError("Expected a WebP icon")
    logs = {"zh-CN": directory / f"{version}.md"}
    for language in ("zh-TW", "en-US"):
        path = directory / f"{version}.{language}.md"
        if path.exists():
            logs[language] = path
    for path in logs.values():
        if not regular(path, 120000).read_text(encoding="utf-8-sig").strip():
            raise ValueError(f"Changelog cannot be blank: {path}")
    return result, icon, logs


def asset(path, version):
    digest = hashlib.sha256()
    with regular(path).open("rb") as source:
        for chunk in iter(lambda: source.read(1024 * 1024), b""):
            digest.update(chunk)
    return {"name": path.name, "size": path.stat().st_size, "sha256": digest.hexdigest(),
            "url": f"https://github.com/{REPOSITORY}/releases/download/v{version}/{path.name}"}


def prepare(root, tag, bundle, output, linux=False):
    metadata, icon, logs = series_files(root, tag)
    version = metadata["version"]
    artifacts = {}
    for platform, patterns in PACKAGES.items():
        if platform == "linux" and not linux:
            continue
        for pattern, arch in patterns.items():
            name = "Yuri_" + pattern.format(version)
            artifacts[name] = {**asset(bundle / name, version), "platform": platform, "arch": arch}
    extras = {p.name for p in bundle.iterdir()} - set(artifacts)
    if extras:
        raise ValueError(f"Unexpected platform package(s): {sorted(extras)}")
    output.mkdir(parents=True, exist_ok=False)
    metadata["assets"] = list(artifacts.values())
    shutil.copyfile(icon, output / "icon.webp")
    metadata["icon"] = asset(output / "icon.webp", version)
    metadata["changelog"] = {}
    for locale, path in logs.items():
        name = "changelog.md" if locale == "zh-CN" else f"changelog.{locale}.md"
        shutil.copyfile(path, output / name)
        metadata["changelog"][locale] = asset(output / name, version)
    manifest = output / "update.json"
    manifest.write_text(json.dumps(metadata, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    all_files = [*artifacts.values(), metadata["icon"], *metadata["changelog"].values(),
                 asset(manifest, version)]
    checksums = "".join(f"{item['sha256']}  {item['name']}\n" for item in all_files)
    (output / "checksums.txt").write_text(checksums, encoding="utf-8")
    return metadata


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--tag", required=True)
    parser.add_argument("--packages", type=Path)
    parser.add_argument("--output", type=Path)
    parser.add_argument("--linux", action="store_true")
    args = parser.parse_args()
    if bool(args.packages) != bool(args.output):
        parser.error("--packages and --output must be set together")
    if args.packages:
        record = prepare(ROOT, args.tag, args.packages, args.output, args.linux)
    else:
        record, _, _ = series_files(ROOT, args.tag)
    print(f"Yuri {record['version']} — {record['codename']}")
