#!/usr/bin/env python3
"""Exercise the packaged Android native player on a disposable rooted emulator.

The fixture opens through the production downloaded-video UI. It measures real
decoded video output, switches parts, and waits beyond delayed native destruction
after each exit. Explicit online reload is covered by the controller self-test.
"""

import argparse
import hashlib
import io
import json
from pathlib import Path
import re
import shlex
import subprocess
import sys
import time
import uuid
import xml.etree.ElementTree as ET

from android_playback_fixture import PARTS, TITLE, configure_settings, create_media


def digest(path):
    value = hashlib.sha256()
    with Path(path).open("rb") as source:
        for block in iter(lambda: source.read(1024 * 1024), b""):
            value.update(block)
    return value.hexdigest()


def verify_report(apk, report, commit):
    result = json.loads(Path(report).read_text())
    cycles = result.get("cycles", [])
    if (result.get("passed") is not True or result.get("commit") != commit
            or result.get("apkSha256") != digest(apk)
            or not cycles
            or ("requestedCycles" in result and len(cycles) != result["requestedCycles"])
            or not all(cycle.get("passed") is True for cycle in cycles)
            or not result.get("installedAbi") or result.get("networkRestored") is not True):
        raise RuntimeError("The APK does not match its successful playback acceptance report")


class Acceptance:
    def __init__(self, args):
        self.args = args
        self.output = args.artifacts.resolve()
        self.output.mkdir(parents=True, exist_ok=True)
        self.package = ""
        self.activity = ""
        self.initial_pid = ""
        self.network_to_restore = []
        self.marker = f"playback-acceptance-{uuid.uuid4()}"
        self.report = {
            "schemaVersion": 1, "passed": False, "commit": args.commit,
            "apkSha256": digest(args.apk), "cycles": [],
            "requestedCycles": args.cycles,
            "scope": "packaged offline playback, part switch, exit and reentry",
            "decoder": "software", "postExitWaitSeconds": args.post_exit_seconds,
        }

    def run(self, command, *, timeout=60, check=True, binary=False, log_output=True):
        result = subprocess.run(command, capture_output=True, text=not binary, timeout=timeout)
        if not binary:
            with (self.output / "commands.log").open("a") as log:
                log.write(f"$ {command!r}\n")
                if log_output:
                    log.write(f"{result.stdout}{result.stderr}\n")
                elif result.returncode:
                    log.write(f"{result.stderr}\n")
        if check and result.returncode:
            raise RuntimeError(f"Command failed ({result.returncode}): {command!r}")
        return result.stdout

    def adb(self, *command, **options):
        return self.run(["adb", "-s", self.args.serial, *command], **options)

    def shell(self, *command, **options):
        return self.adb("shell", shlex.join(command), **options).strip()

    def pid(self):
        return self.shell("pidof", self.package, check=False)

    def journal(self):
        value = self.shell("cat", f"/data/user/0/{self.package}/files/startup_recovery.json",
                           check=False, log_output=False)
        try:
            return json.loads(value)
        except ValueError:
            return {}

    def wait_healthy(self, previous_attempt):
        deadline = time.monotonic() + 75
        while time.monotonic() < deadline:
            pid = self.pid()
            record = self.journal()
            if (pid and record.get("status") == "healthy" and record.get("stage") == "ready"
                    and record.get("attemptId", 0) > previous_attempt):
                return pid
            if record.get("status") == "blocked":
                raise RuntimeError("The app entered startup recovery before playback acceptance")
            time.sleep(.5)
        raise RuntimeError("The app did not complete healthy startup before playback acceptance")

    def fresh_logs(self):
        logs = self.adb("logcat", "-d", "-v", "threadtime", log_output=False)
        if self.marker not in logs:
            (self.output / "logcat.txt").write_text(logs)
            raise RuntimeError("Playback log marker was lost; native crash evidence is incomplete")
        fresh = logs.split(self.marker, 1)[1]
        (self.output / "logcat.txt").write_text(fresh)
        return fresh

    def disable_network(self):
        # Remember the emulator's original service state so a local invocation
        # leaves its connectivity as it found it, including failure paths.
        for service, key in [("wifi", "wifi_on"), ("data", "mobile_data")]:
            previous = self.shell("settings", "get", "global", key)
            if previous == "1":
                self.network_to_restore.append(service)
                self.shell("svc", service, "disable")

    def restore_network(self):
        for service in self.network_to_restore:
            self.shell("svc", service, "enable")
        self.network_to_restore.clear()
        self.report["networkRestored"] = True

    def check_alive(self):
        pid = self.pid()
        if not pid:
            # First-boot emulators can momentarily return an empty pidof result.
            # A replacement PID still fails, including recovery restarts.
            time.sleep(.2)
            pid = self.pid()
        if not pid or pid != self.initial_pid:
            raise RuntimeError(f"App process changed during playback ({self.initial_pid} -> {pid})")
        logs = self.fresh_logs()
        if re.search(rf"ANR in {re.escape(self.package)}\b", logs):
            raise RuntimeError("The app generated a new ANR")
        app_lines = [line for line in logs.splitlines()
                     if re.search(rf"\s{re.escape(self.initial_pid)}\s", line)]
        failure = re.compile(
            r"Fatal signal|FORTIFY:|FATAL EXCEPTION|Failed to lookup symbol|"
            r"MediaKitEventLoopHandlerCallback.*not found|Exception caught by widgets library"
        )
        errors = [line for line in app_lines if failure.search(line)]
        if errors:
            self.report["nativeErrors"] = errors[-10:]
            raise RuntimeError("A new native crash or player initialization error was logged")

    def ui(self):
        self.shell("uiautomator", "dump", "/data/local/tmp/playback-ui.xml", timeout=20)
        xml = self.shell("cat", "/data/local/tmp/playback-ui.xml")
        (self.output / "latest-ui.xml").write_text(xml)
        return list(ET.fromstring(xml).iter("node"))

    def tap(self, label, *, timeout=20, below=0):
        deadline = time.monotonic() + timeout
        while time.monotonic() < deadline:
            if self.initial_pid:
                self.check_alive()
            candidates = []
            for node in self.ui():
                texts = node.get("text", "").splitlines() + node.get("content-desc", "").splitlines()
                if label == "Me":
                    # A page-level "Me\nSearch" label is not a tappable avatar.
                    # Do not let it silently turn a missing profile into a
                    # misleading "Missing Downloads" failure.
                    profile = node.get("resource-id", "").split("/")[-1] == "yuri_home_profile"
                    if not profile and [text for text in texts if text.strip()] != ["Me"]:
                        continue
                elif label not in texts:
                    continue
                if node.get("clickable") != "true":
                    continue
                bounds = [int(value) for value in re.findall(r"\d+", node.get("bounds", ""))]
                if len(bounds) == 4 and bounds[1] >= below and node.get("enabled") == "true":
                    area = (bounds[2] - bounds[0]) * (bounds[3] - bounds[1])
                    if area > 0:
                        candidates.append((area, bounds))
            if candidates:
                # Flutter may merge a label into a clickable page ancestor.
                # Choose the smallest matching control, such as the Me tab.
                _, bounds = min(candidates)
                self.shell("input", "tap", str((bounds[0] + bounds[2]) // 2),
                           str((bounds[1] + bounds[3]) // 2))
                return
            time.sleep(.3)
        raise RuntimeError(f"Missing playback control {label!r}")

    def screenshot(self, name):
        from PIL import Image
        data = self.adb("exec-out", "screencap", "-p", binary=True)
        (self.output / f"{name}.png").write_bytes(data)
        return Image.open(io.BytesIO(data)).convert("RGB")

    def frame_marker(self, image, channel):
        # Work only in the portrait playback area. Download thumbnails and UI
        # artwork cannot satisfy this mask; fixture covers are empty.
        width, height = image.size
        image = image.crop((width // 10, height // 30, width * 9 // 10, height * 2 // 5))
        pixels = image.load()
        colored = []
        for y in range(0, image.height, 3):
            for x in range(0, image.width, 3):
                rgb = pixels[x, y]
                if rgb[channel] > 120 and rgb[channel] > max(rgb[i] for i in range(3) if i != channel) + 65:
                    colored.append((x, y))
        if len(colored) < image.width * image.height / 9 * .18:
            return None
        min_x = min(x for x, _ in colored)
        max_x = max(x for x, _ in colored)
        min_y = min(y for _, y in colored)
        max_y = max(y for _, y in colored)
        white = []
        # The generated moving square occupies the middle band of the video.
        # Excluding the header and progress controls prevents their appearance
        # from being mistaken for motion in a frozen decoded frame.
        band_top = min_y + int((max_y - min_y) * .35)
        band_bottom = min_y + int((max_y - min_y) * .56)
        for y in range(band_top, band_bottom, 2):
            for x in range(min_x + 8, max_x - 8, 2):
                rgb = pixels[x, y]
                if min(rgb) > 215:
                    white.append(x)
        if len(white) < 20:
            return None
        return sum(white) / len(white)

    def wait_video(self, name, channel):
        deadline = time.monotonic() + self.args.frame_timeout
        previous = None
        samples = []
        while time.monotonic() < deadline:
            self.check_alive()
            image = self.screenshot(f"{name}-{len(samples)}")
            marker = self.frame_marker(image, channel)
            if marker is not None:
                samples.append(marker)
                if previous is not None and abs(marker - previous) > image.width * .05:
                    return {"markerPositions": samples, "actualVideoAdvanced": True}
                previous = marker
            time.sleep(.7)
        raise RuntimeError(f"No advancing decoded video for {name}")

    def prepare(self):
        if not re.fullmatch(r"emulator-\d+", self.args.serial):
            raise RuntimeError("Playback acceptance requires an explicit disposable emulator serial")
        if self.shell("getprop", "ro.kernel.qemu") != "1":
            raise RuntimeError("The selected device is not an Android emulator")
        self.adb("root")
        self.adb("wait-for-device")
        if self.shell("id", "-u") != "0":
            raise RuntimeError("Playback acceptance requires a rootable test image")
        metadata = self.run([str(self.args.aapt), "dump", "badging", str(self.args.apk)])
        self.package = re.search(r"package: name='([^']+)'", metadata).group(1)
        self.activity = re.search(r"launchable-activity: name='([^']+)'", metadata).group(1)
        if not self.package.startswith("io.github.sanshanhyo.expiliplus"):
            raise RuntimeError("Unexpected APK package")
        native = re.search(r"native-code: (.+)", metadata)
        supported = re.findall(r"'([^']+)'", native.group(1)) if native else []
        guest = self.shell("getprop", "ro.product.cpu.abilist").split(",")
        abi = next((value for value in guest if value in supported), None)
        if not abi:
            raise RuntimeError("APK native libraries are incompatible with the emulator")
        self.adb("install", "--abi", abi, "-r", "-d", str(self.args.apk), timeout=120)
        package_info = self.shell("dumpsys", "package", self.package)
        if not re.search(rf"primaryCpuAbi={re.escape(abi)}\b", package_info):
            raise RuntimeError("Installed APK selected an unexpected native ABI")
        self.report.update({"package": self.package, "installedAbi": abi,
                            "guestAbis": guest, "device": self.args.serial})
        self.shell("am", "force-stop", self.package)
        previous_attempt = self.journal().get("attemptId", 0)
        self.shell("am", "start", "-n", f"{self.package}/{self.activity}")
        hive = f"/data/user/0/{self.package}/files/hive"
        self.wait_healthy(previous_attempt)
        self.shell("am", "force-stop", self.package)
        settings = self.output / "settings"
        settings.mkdir(exist_ok=True)
        for box in ["setting", "localcache"]:
            self.adb("pull", f"{hive}/{box}.hive", str(settings / f"{box}.hive"), check=False)
        configure_settings(settings, self.args.packages, self.run)
        uid = self.shell("stat", "-c", "%u", f"/data/user/0/{self.package}/files")
        if not uid.isdigit():
            raise RuntimeError("The app settings directory has no valid owner UID")
        for box in ["setting", "localcache"]:
            temporary = f"/data/local/tmp/playback-{box}.hive"
            self.adb("push", str(settings / f"{box}.hive"), temporary)
            self.shell("cp", temporary, f"{hive}/{box}.hive")
            self.shell("chown", f"{uid}:{uid}", f"{hive}/{box}.hive")
            self.shell("restorecon", f"{hive}/{box}.hive")
            self.shell("rm", temporary)
        fixture = create_media(self.output / "fixture")
        remote = f"/sdcard/Android/data/{self.package}/files/download"
        self.shell("mkdir", "-p", remote)
        # Replace only this test's reserved synthetic download group.
        self.shell("rm", "-rf", f"{remote}/{fixture.name}")
        self.adb("push", str(fixture), remote, timeout=60)
        # Root ADB writes to emulated storage with root-owned 2770 directories.
        # Set ownership on its backing storage so the real app can traverse its
        # own download entries through Android's FUSE mount.
        backing = f"/data/media/0/Android/data/{self.package}/files/download"
        self.shell("chown", f"{uid}:{uid}", backing)
        self.shell("chmod", "0755", backing)
        self.shell("chown", "-R", f"{uid}:{uid}", f"{backing}/{fixture.name}")
        self.shell("chmod", "-R", "u+rwX,go+rX", f"{backing}/{fixture.name}")
        self.shell("restorecon", "-RF", f"{backing}/{fixture.name}")
        self.shell("stat", "-c", "%s", f"{backing}/{fixture.name}/1/entry.json")
        self.disable_network()
        self.shell("log", "-t", "PlaybackAcceptance", self.marker)
        previous_attempt = self.journal().get("attemptId", 0)
        self.shell("am", "start", "-n", f"{self.package}/{self.activity}")
        self.initial_pid = self.wait_healthy(previous_attempt)
        self.tap("Me")
        self.tap("Downloads")
        self.tap(TITLE)

    def execute(self):
        self.prepare()
        self.report["initialPid"] = self.initial_pid
        for cycle in range(1, self.args.cycles + 1):
            started = time.monotonic()
            self.tap(PARTS[0][0])
            blue = self.wait_video(f"cycle-{cycle}-blue", PARTS[0][2])
            # Part rows remain below the portrait player. Switching exercises
            # production setDataSource without replacing the page/controller.
            self.tap(PARTS[1][0])
            red = self.wait_video(f"cycle-{cycle}-red", PARTS[1][2])
            self.shell("input", "keyevent", "4")
            deadline = time.monotonic() + self.args.post_exit_seconds
            while time.monotonic() < deadline:
                self.check_alive()
                time.sleep(.5)
            self.tap(PARTS[0][0], timeout=15)
            reentry = self.wait_video(f"cycle-{cycle}-reentry", PARTS[0][2])
            self.shell("input", "keyevent", "4")
            deadline = time.monotonic() + self.args.post_exit_seconds
            while time.monotonic() < deadline:
                self.check_alive()
                time.sleep(.5)
            self.report["cycles"].append({
                "cycle": cycle, "pid": self.pid(), "blue": blue, "red": red,
                "reentry": reentry, "elapsedSeconds": time.monotonic() - started,
                "passed": True,
            })
            self.save()
        self.check_alive()
        self.report["passed"] = True
        self.save()

    def save(self):
        (self.output / "acceptance.json").write_text(json.dumps(self.report, indent=2) + "\n")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--apk", type=Path, required=True)
    parser.add_argument("--commit", required=True)
    parser.add_argument("--serial")
    parser.add_argument("--aapt", type=Path)
    parser.add_argument("--packages", type=Path, default=Path(".dart_tool/package_config.json"))
    parser.add_argument("--artifacts", type=Path, default=Path("build/playback-acceptance"))
    parser.add_argument("--cycles", type=int, default=4)
    parser.add_argument("--post-exit-seconds", type=float, default=10)
    parser.add_argument("--frame-timeout", type=float, default=20)
    parser.add_argument("--verify-report", type=Path)
    args = parser.parse_args()
    if args.verify_report:
        verify_report(args.apk, args.verify_report, args.commit)
        print("Packaged Android playback acceptance report verified")
        return
    if not args.serial or not args.aapt or args.cycles < 1 or args.post_exit_seconds <= 5 or args.frame_timeout <= 0:
        parser.error("Supply --serial, --aapt, positive cycles/frame timeout and post-exit wait greater than 5 seconds")
    acceptance = Acceptance(args)
    try:
        acceptance.execute()
    except Exception as error:
        acceptance.report["error"] = str(error)
        acceptance.save()
        if acceptance.package:
            try:
                logs = acceptance.adb("logcat", "-d", "-v", "threadtime", log_output=False)
                (acceptance.output / "logcat.txt").write_text(logs.split(acceptance.marker, 1)[-1])
                acceptance.screenshot("failure")
            except Exception:
                pass
        print(f"::error::Android playback acceptance failed: {error}", file=sys.stderr)
    finally:
        try:
            acceptance.restore_network()
        except Exception as error:
            acceptance.report["passed"] = False
            acceptance.report["cleanupError"] = str(error)
        acceptance.save()
    if acceptance.report["passed"] is not True:
        raise SystemExit(1)
    print(f"Android playback acceptance passed for {acceptance.report['apkSha256']}")


if __name__ == "__main__":
    main()
