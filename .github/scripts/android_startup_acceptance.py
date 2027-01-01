#!/usr/bin/env python3
"""Exercise the unchanged ARM64 release APK on a disposable, rooted emulator.

Current Google APIs x86_64 images include Google's ARM64 native bridge.
The gate checks the guest ABI and installed package ABI rather than substituting
an x86 APK. See developer.android.com/studio/releases/emulator#30.0.0.
The workflow uses API 35 because the legacy API 30 bridge lacks instructions
used by the current Flutter ARM64 engine.
All private-data fixtures are synthetic and confined to this emulator/package.
"""

import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shlex
import shutil
import subprocess
import sys
import time
import urllib.request
import xml.etree.ElementTree as ET
import zipfile


BASELINE_URL = (
    "https://github.com/sanshanhyo/ExPiliPlus/releases/download/v1.0.3/"
    "ExPiliplus_android_1.0.3_arm64-v8a.apk"
)
BASELINE_SHA256 = "408ba5d01c16e16a43d077b2476793850262c0b107b8efd81507c628f80665f9"
NEXT_LABELS = [
    ["Get started", "开始", "開始"],
    ["Start fresh", "全新开始", "全新開始"],
    ["Next", "下一步"],
    ["Not now", "暂不登录", "暫不登入"],
    ["Start using Yuri", "Start using ExPiliPlus", "开始使用", "開始使用"],
]


def digest(path):
    value = hashlib.sha256()
    with Path(path).open("rb") as source:
        for block in iter(lambda: source.read(1024 * 1024), b""):
            value.update(block)
    return value.hexdigest()


def verify_report(apk, report, commit):
    result = json.loads(Path(report).read_text())
    if (result.get("passed") is not True or result.get("commit") != commit
            or result.get("apkSha256") != digest(apk)):
        raise RuntimeError("The APK does not match its successful startup acceptance report")


class Acceptance:
    def __init__(self, args):
        self.args = args
        self.apk = args.apk.resolve()
        self.output = args.artifacts.resolve()
        self.output.mkdir(parents=True, exist_ok=True)
        self.serial = args.serial
        self.package = ""
        self.uid = ""
        self.results = []
        self.hash = digest(self.apk)

    def run(self, command, *, timeout=60, check=True):
        result = subprocess.run(command, text=True, capture_output=True, timeout=timeout)
        with (self.output / "commands.log").open("a") as log:
            log.write(f"$ {command!r}\n{result.stdout}{result.stderr}\n")
        if check and result.returncode:
            raise RuntimeError(f"Command failed ({result.returncode}): {command!r}\n{result.stderr[-2000:]}")
        return result.stdout

    def adb(self, *command, **options):
        return self.run(["adb", "-s", self.serial, *command], **options)

    def shell(self, *command, **options):
        return self.adb("shell", shlex.join(command), **options).strip()

    @property
    def files(self):
        return f"/data/user/0/{self.package}/files"

    def pid(self):
        return self.shell("pidof", self.package, check=False)

    def stop(self):
        self.shell("am", "force-stop", self.package)

    def start(self, previous=None):
        if previous is None:
            previous = self.journal().get("attemptId", 0)
        self.shell("am", "start", "-n", f"{self.package}/com.example.piliplus.MainActivity")
        return previous

    def wait_pid(self):
        deadline = time.monotonic() + 10
        while time.monotonic() < deadline:
            pid = self.pid()
            if pid:
                return pid
            time.sleep(.1)
        raise RuntimeError("The main app process did not start")

    def native_ready(self, pid):
        logs = self.adb("logcat", "-d", "-v", "brief", "-s", "StartupWatchdog:I", "*:S")
        return re.search(rf"I/StartupWatchdog\(\s*{re.escape(pid)}\): complete .*kind=healthy", logs) is not None

    def journal(self):
        try:
            return json.loads(self.shell("cat", f"{self.files}/startup_recovery.json", check=False))
        except (json.JSONDecodeError, ValueError):
            return {}

    def wait_healthy(self, previous_attempt=0, timeout=75):
        deadline = time.monotonic() + timeout
        while time.monotonic() < deadline:
            record = self.journal()
            if (record.get("status") == "healthy" and record.get("stage") == "ready"
                    and record.get("attemptId", 0) > previous_attempt
                    and record.get("buildId") == self.args.commit and self.pid()
                    and self.native_ready(self.pid())):
                return record
            if record.get("status") == "blocked":
                raise RuntimeError("Startup entered the blocked recovery state")
            time.sleep(1)
        raise RuntimeError(f"No healthy startup within {timeout}s; last record={self.journal()}")

    def cold(self):
        self.stop()
        previous = self.start()
        return self.wait_healthy(previous)

    def ui(self):
        self.shell("uiautomator", "dump", "/data/local/tmp/startup-ui.xml", timeout=25)
        return self.shell("cat", "/data/local/tmp/startup-ui.xml")

    def tap(self, labels=(), *, resource_id=None, timeout=20, wait_only=False):
        deadline = time.monotonic() + timeout
        while time.monotonic() < deadline:
            xml = self.ui()
            for node in ET.fromstring(xml).iter("node"):
                values = node.get("text", "").splitlines() + node.get("content-desc", "").splitlines()
                match = (node.get("resource-id", "").endswith(f":id/{resource_id}")
                         if resource_id else any(label in values for label in labels))
                if match and node.get("enabled") == "true":
                    bounds = [int(value) for value in re.findall(r"\d+", node.get("bounds", ""))]
                    if len(bounds) == 4 and bounds[2] > bounds[0] and bounds[3] > bounds[1]:
                        if wait_only:
                            return
                        self.shell("input", "tap", str((bounds[0] + bounds[2]) // 2),
                                   str((bounds[1] + bounds[3]) // 2))
                        time.sleep(.6)
                        return
            time.sleep(.5)
        raise RuntimeError(f"Interactive control missing: {resource_id or labels}")

    def capture(self, name, *, include_journal=True):
        xml = self.ui()
        (self.output / f"{name}.xml").write_text(xml)
        self.shell("screencap", "-p", "/data/local/tmp/startup-screen.png")
        self.adb("pull", "/data/local/tmp/startup-screen.png", str(self.output / f"{name}.png"))
        if include_journal:
            (self.output / f"{name}-journal.json").write_text(json.dumps(self.journal(), indent=2))
        self.results.append({"scenario": name, "pid": self.pid(), "passed": True})

    def install(self, apk):
        self.adb("install", "--abi", "arm64-v8a", "-r", str(apk), timeout=120)
        package_info = self.shell("dumpsys", "package", self.package)
        if not re.search(r"primaryCpuAbi=arm64-v8a\b", package_info):
            raise RuntimeError("Installed package did not select ARM64 native libraries")

    def fixture(self, command, *directories):
        output = self.run(["dart", f"--packages={self.args.packages.resolve()}",
                           str(self.args.fixture.resolve()), command,
                           *[str(path) for path in directories]], timeout=60)
        return json.loads(output.strip().splitlines()[-1])

    def pull_hive(self, name):
        target = self.output / name
        target.mkdir()
        for box in ["setting", "account", "historyword", "watchprogress", "localcache",
                    "userinfo", "video", "reply"]:
            self.adb("pull", f"{self.files}/hive/{box}.hive", str(target / f"{box}.hive"))
        return target

    def put_file(self, local, remote):
        temporary = "/data/local/tmp/startup-acceptance-file"
        self.adb("push", str(local), temporary)
        self.shell("cp", temporary, remote)
        self.shell("chown", f"{self.uid}:{self.uid}", remote)
        self.shell("restorecon", remote)
        self.shell("rm", "-f", temporary)

    def push_hive(self, source):
        if self.pid():
            raise RuntimeError("Refusing to change Hive while the app is running")
        for file in source.glob("*.hive"):
            self.put_file(file, f"{self.files}/hive/{file.name}")

    def preservation(self, baseline, name):
        self.stop()
        actual = self.pull_hive(f"{name}-hive")
        result = self.fixture("verify", baseline, actual)
        remote_hash = self.shell("sha256sum", f"{self.files}/download/startup-acceptance.bin").split()[0]
        if remote_hash != self.download_hash or result.get("passed") is not True:
            raise RuntimeError("Account/history/progress/download preservation failed")
        result["downloadPreserved"] = True
        (self.output / f"{name}-preservation.json").write_text(json.dumps(result, indent=2))

    def seed_download(self):
        download = self.output / "download-sentinel.bin"
        download.write_bytes(b"Synthetic preserved download for release acceptance\x00\x01\x02")
        self.download_hash = digest(download)
        self.shell("mkdir", "-p", f"{self.files}/download")
        self.put_file(download, f"{self.files}/download/startup-acceptance.bin")

    def configure_guest(self):
        self.adb("wait-for-device", timeout=20)
        if not self.serial.startswith("emulator-") or self.shell("getprop", "ro.kernel.qemu") != "1":
            raise RuntimeError("Acceptance is restricted to a disposable Android emulator")
        self.acquire_root()
        abis = self.shell("getprop", "ro.product.cpu.abilist").split(",")
        if "arm64-v8a" not in abis:
            raise RuntimeError("The guest does not expose the required ARM64 native bridge")
        self.guest = {"abis": abis, "api": self.shell("getprop", "ro.build.version.sdk"),
                      "nativeBridge": self.shell("getprop", "ro.dalvik.vm.native.bridge")}
        self.shell("settings", "put", "global", "window_animation_scale", "0")
        self.shell("settings", "put", "global", "transition_animation_scale", "0")
        self.shell("settings", "put", "global", "animator_duration_scale", "0")
        self.set_offline()

    def acquire_root(self):
        # adb root restarts adbd. Its connection can close before the client
        # receives a reply, so only the reconnected shell's actual UID proves
        # success. The caller has already restricted this to an emulator.
        deadline = time.monotonic() + 30
        for _ in range(3):
            if time.monotonic() >= deadline:
                break
            try:
                self.adb("wait-for-device", timeout=5)
            except subprocess.TimeoutExpired:
                continue
            if self.shell("id", "-u", check=False, timeout=5) == "0":
                return
            response = self.adb("root", check=False, timeout=5)
            if "cannot run as root" in response.lower():
                raise RuntimeError("The CI system image refuses adb root; use a rootable Google APIs image")
            for _ in range(3):
                if time.monotonic() >= deadline:
                    break
                try:
                    self.adb("wait-for-device", timeout=5)
                except subprocess.TimeoutExpired:
                    break
                if self.shell("id", "-u", check=False, timeout=5) == "0":
                    return
                time.sleep(.5)
        raise RuntimeError("Could not acquire adb root after reconnecting; the ARM64 acceptance requires a rootable emulator")

    def set_offline(self):
        # The emulator can attach its simulated cellular subscription after
        # boot. Airplane mode prevents that late attachment from restoring a
        # default network after svc data disable has already returned.
        self.shell("cmd", "connectivity", "airplane-mode", "enable")
        self.shell("svc", "wifi", "disable")
        self.shell("svc", "data", "disable")
        self.verify_offline()

    def verify_offline(self):
        deadline = time.monotonic() + 20
        while time.monotonic() < deadline:
            connectivity = self.shell("dumpsys", "connectivity")
            # AOSP API 30 and newer report the current default Network here.
            # Do not infer offline from radio settings alone: an Ethernet or
            # other default network could still carry application traffic.
            state = re.search(r"^\s*Active default network:\s*(\S+)\s*$",
                              connectivity, re.MULTILINE | re.IGNORECASE)
            if state and state[1].lower() in {"none", "null", "-1"}:
                (self.output / "offline-connectivity.txt").write_text(connectivity)
                return
            time.sleep(1)
        raise RuntimeError("Guest still has a default network, or its offline state could not be verified")

    def verify_apk(self):
        with zipfile.ZipFile(self.apk) as archive:
            abis = {name.split("/")[1] for name in archive.namelist() if name.startswith("lib/")}
            if abis != {"arm64-v8a"} or "lib/arm64-v8a/libapp.so" not in archive.namelist():
                raise RuntimeError("Input must be the exact split ARM64 release APK")
        badging = self.run([self.args.aapt, "dump", "badging", str(self.apk)])
        package = re.search(r"package: name='([^']+)'", badging)
        if package is None or package[1] not in {
            "io.github.sanshanhyo.expiliplus", "io.github.sanshanhyo.expiliplus.dev"
        }:
            raise RuntimeError("Unexpected APK package")
        self.package = package[1]

    def certificate(self, apk):
        text = self.run([self.args.apksigner, "verify", "--print-certs", str(apk)])
        match = re.search(r"Signer #1 certificate SHA-256 digest: ([0-9a-f]+)", text)
        if match is None:
            raise RuntimeError("Unable to verify APK signing certificate")
        return match[1]

    def upgrade(self):
        old = self.output / "baseline-v1.0.3-arm64.apk"
        request = urllib.request.Request(BASELINE_URL, headers={"User-Agent": "ExPiliPlus-startup-acceptance"})
        with urllib.request.urlopen(request, timeout=60) as response, old.open("wb") as output:
            shutil.copyfileobj(response, output)
        if digest(old) != BASELINE_SHA256:
            raise RuntimeError("Published v1.0.3 APK digest differs from the pinned baseline")
        same_signer = self.certificate(old) == self.certificate(self.apk)
        if self.args.require_upgrade and (not same_signer or self.package.endswith(".dev")):
            raise RuntimeError("Tagged Android release requires a signed v1.0.3 upgrade test")
        self.stop()
        if same_signer and not self.package.endswith(".dev"):
            self.adb("uninstall", self.package)
            self.install(old)
            self.start()
            # Verify old app UI before seeding a representative existing-user state.
            self.tap(NEXT_LABELS[0], timeout=60)
            self.stop()
            self.uid = self.shell("stat", "-c", "%u", self.files)
            baseline = self.pull_hive("old-version-hive")
            self.fixture("seed", baseline)
            self.push_hive(baseline)
            self.upgrade_mode = "published-v1.0.3"
        else:
            # Artifact builds may intentionally use the debug signing fallback.
            # They still exercise PackageManager's data-preserving -r install.
            self.upgrade_mode = "same-candidate-reinstall-different-signing-certificate"
            print("::notice::Using candidate reinstall for this artifact-only signing configuration")
            baseline = self.pull_hive("reinstall-version-hive")
            self.fixture("seed", baseline)
            self.push_hive(baseline)
        self.seed_download()
        self.install(self.apk)
        previous = self.start()
        self.wait_healthy(previous)
        if self.upgrade_mode == "published-v1.0.3":
            self.tap(["Hello, Yuri", "你好，Yuri"])
        self.tap(["Me", "我的"])
        self.capture("upgrade-home-interactive")
        self.preservation(baseline, "upgrade")

    def exercise(self):
        self.verify_apk()
        self.configure_guest()
        self.install(self.apk)
        self.shell("pm", "clear", self.package)
        previous = self.start()
        self.wait_healthy(previous)
        self.uid = self.shell("stat", "-c", "%u", self.files)
        self.capture("fresh-onboarding")
        for labels in NEXT_LABELS:
            self.tap(labels)
        self.tap(["Me", "我的"])
        self.capture("fresh-home-interactive")
        self.set_offline()
        self.cold()
        self.verify_offline()
        self.tap(["Me", "我的"])
        self.capture("offline-cold-home")
        self.upgrade()

        good = self.pull_hive("known-good-hive")
        self.fixture("seed", good)
        self.push_hive(good)
        self.seed_download()
        previous = self.start()
        record = self.wait_healthy(previous)
        if record.get("lastKnownGood", {}).get("values", {}).get("uiScale") != 1.25:
            raise RuntimeError("Known-good nondefault configuration was not saved")
        self.capture("known-good-custom-scale")
        self.stop()
        bad = self.pull_hive("bad-config-hive")
        self.fixture("poison", bad)
        self.push_hive(bad)
        self.start()
        original_pid = self.wait_pid()
        recovered = self.wait_healthy(record["attemptId"])
        if self.pid() == original_pid or recovered["attemptId"] < record["attemptId"] + 2:
            raise RuntimeError("Invalid startup configuration did not cause a fresh safe process")
        self.tap(["Me", "我的"])
        self.capture("automatic-config-recovery")
        self.preservation(good, "config-recovery")

        # Block a real disk read without adding any test switch to the app.
        # Replacing the path after the process opens the FIFO does not unblock
        # that reader. The native retry must retire it and launch a fresh one.
        journal_path = f"{self.files}/startup_recovery.json"
        previous_attempt = self.journal()["attemptId"]
        self.shell("mv", journal_path, f"{journal_path}.acceptance-backup")
        try:
            self.shell("mkfifo", journal_path)
            self.shell("chown", f"{self.uid}:{self.uid}", journal_path)
            self.shell("restorecon", journal_path)
            self.start(previous_attempt)
            stuck_pid = self.wait_pid()
            self.tap(resource_id="startup_recovery_retry", timeout=70, wait_only=True)
            self.capture("native-timeout-prompt", include_journal=False)
            time.sleep(2)
            if self.pid() != stuck_pid:
                raise RuntimeError("Native timeout killed the app without user action")
            self.shell("rm", "-f", journal_path)
            self.shell("mv", f"{journal_path}.acceptance-backup", journal_path)
            self.tap(resource_id="startup_recovery_retry", timeout=70)
            self.wait_healthy(previous_attempt)
            if self.pid() == stuck_pid:
                raise RuntimeError("Native recovery reused the stalled process")
            self.tap(["Me", "我的"])
            self.capture("native-timeout-retry")
            self.preservation(good, "native-timeout")
        finally:
            # On failure preserve a usable file for diagnostics/teardown.
            self.stop()
            self.shell("sh", "-c", f"if [ -p {journal_path} ]; then rm {journal_path}; fi; "
                       f"if [ -f {journal_path}.acceptance-backup ]; then "
                       f"mv {journal_path}.acceptance-backup {journal_path}; fi", check=False)
        if digest(self.apk) != self.hash:
            raise RuntimeError("Candidate APK bytes changed during acceptance")

    def diagnostics(self):
        (self.output / "logcat.txt").write_text(self.adb("logcat", "-d", "-t", "5000", check=False))
        (self.output / "activities.txt").write_text(self.shell("dumpsys", "activity", "activities", check=False))
        try:
            self.capture("last-state")
        except (RuntimeError, subprocess.TimeoutExpired, ET.ParseError):
            pass

    def report(self, passed, error=None):
        result = {"passed": passed, "commit": self.args.commit, "apkSha256": self.hash,
                  "package": self.package, "guest": getattr(self, "guest", {}),
                  "upgradeMode": getattr(self, "upgrade_mode", None),
                  "scenarios": self.results, "error": error}
        (self.output / "acceptance.json").write_text(json.dumps(result, indent=2))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--apk", type=Path, required=True)
    parser.add_argument("--commit", required=True)
    parser.add_argument("--artifacts", type=Path, default=Path("build/startup-acceptance"))
    parser.add_argument("--serial", default=os.environ.get("ANDROID_SERIAL", "emulator-5554"))
    parser.add_argument("--aapt", default="aapt")
    parser.add_argument("--apksigner", default="apksigner")
    parser.add_argument("--fixture", type=Path, default=Path(".github/scripts/startup_hive_fixture.dart"))
    parser.add_argument("--packages", type=Path, default=Path(".dart_tool/package_config.json"))
    parser.add_argument("--require-upgrade", action="store_true", default=bool(os.environ.get("STARTUP_RELEASE_TAG")))
    parser.add_argument("--verify-report", type=Path)
    args = parser.parse_args()
    if args.verify_report:
        verify_report(args.apk, args.verify_report, args.commit)
        return
    acceptance = Acceptance(args)
    try:
        acceptance.exercise()
    except Exception as error:
        acceptance.report(False, str(error))
        print(f"::error::ARM64 startup acceptance failed: {error}")
        raise
    else:
        acceptance.report(True)
        print(f"ARM64 startup acceptance passed for {acceptance.hash}")
    finally:
        acceptance.diagnostics()


if __name__ == "__main__":
    main()
