"""Check both physical-device APKs before they leave the Dev job."""
import datetime
import hashlib
import os
from pathlib import Path
import re
import subprocess
import sys
import zipfile

PACKAGE = "io.github.sanshanhyo.expiliplus.dev"
DEV_CERT = "40156d8497234ff7c6fbcc36a99b80a5baca0268786ab76c2af1f5ad16422944"
ABIS = {"arm64": {"arm64-v8a"}, "universal": {"armeabi-v7a", "arm64-v8a", "x86_64"}}


def verify(apk, expected, tools, version, code):
    certs = subprocess.check_output(
        [tools / "apksigner", "verify", "--print-certs", apk], text=True
    )
    if re.findall(r"Signer #\d+ certificate SHA-256 digest: ([\da-fA-F]+)", certs.lower(), re.I) != [DEV_CERT]:
        raise ValueError(f"Unexpected Dev signer: {apk.name}")
    info = subprocess.check_output([tools / "aapt", "dump", "badging", apk], text=True)
    for field, value in (("name", PACKAGE), ("versionCode", code), ("versionName", version)):
        if f"{field}='{value}'" not in info.splitlines()[0]:
            raise ValueError(f"Invalid {field} for {apk.name}")
    if "application-label:'Yuri Dev'" not in info or "application-debuggable" in info:
        raise ValueError(f"Unexpected Dev application label or debug status: {apk.name}")
    with zipfile.ZipFile(apk) as archive:
        for lib in ("libapp.so", "libflutter.so", "libyuri_lua.so", "libmpv.so"):
            found = {p.split("/")[1] for p in archive.namelist()
                     if p.startswith("lib/") and p.endswith("/" + lib)}
            if found != expected:
                raise ValueError(f"Unexpected {lib} architectures in {apk.name}: {found}")
    with apk.open("rb") as source:
        return hashlib.file_digest(source, "sha256").hexdigest()


def main(folder):
    tools = Path(os.environ["ANDROID_HOME"]) / "build-tools" / "36.0.0"
    version = os.environ["native_version"]
    code = os.environ["version_code"]
    lines = [f"# Source: {os.environ['GITHUB_SHA']}",
             f"# UTC: {datetime.datetime.now(datetime.timezone.utc).isoformat()}",
             f"# Package: {PACKAGE}", f"# Build: {code}", f"# Signer SHA-256: {DEV_CERT}"]
    for arch, abis in ABIS.items():
        apk = folder / f"Yuri-Dev-{version}-Android-{arch}.apk"
        lines.append(f"{verify(apk, abis, tools, version, code)}  {apk.name}")
    (folder / "Yuri-Dev-Android-checksums.txt").write_text("\n".join(lines) + "\n")
    print("\n".join(lines))


if __name__ == "__main__":
    main(Path(sys.argv[1]))
