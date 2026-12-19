"""Offline checks for directory validation and server-health transitions."""

from copy import deepcopy
from datetime import datetime, timedelta, timezone
import io
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parent))
import sponsorblock_health as health


FIRST = "https://first.example"
SECOND = "https://second.example"
THIRD = "https://third.example"
NOW = datetime(2026, 12, 12, 0, 0, tzinfo=timezone.utc)


def directory(servers=None):
    return {
        "version": 1,
        "timeout": 3000,
        "servers": [FIRST, SECOND] if servers is None else servers,
        "unhealthy": [],
    }


def empty_state():
    return {"version": 1, "servers": {}}


def probe_with_failed(*failed):
    return lambda server: health.ProbeResult(
        server not in failed, "timeout" if server in failed else ""
    )


class HealthTransitionsTest(unittest.TestCase):
    def test_three_consecutive_failures_mark_and_success_recovers(self):
        catalog, state = directory(), empty_state()
        for attempt in range(1, 4):
            catalog, state, summary = health.check_directory(
                catalog, state, probe=probe_with_failed(SECOND),
                now=NOW + timedelta(hours=12 * attempt),
            )
            self.assertEqual(state["servers"][SECOND]["consecutiveFailures"], attempt)
            self.assertEqual(catalog["unhealthy"], [] if attempt < 3 else [SECOND])
            self.assertTrue(summary["marksUpdated"])
        catalog, state, _ = health.check_directory(
            catalog, state, probe=probe_with_failed(), now=NOW + timedelta(days=2),
        )
        self.assertEqual(catalog["unhealthy"], [])
        self.assertEqual(state["servers"][SECOND]["consecutiveFailures"], 0)
        self.assertIsNone(state["servers"][SECOND]["lastError"])

    def test_success_breaks_failure_streak(self):
        catalog, state = directory(), empty_state()
        for failed in [(SECOND,), (SECOND,), (), (SECOND,)]:
            catalog, state, _ = health.check_directory(
                catalog, state, probe=probe_with_failed(*failed), now=NOW,
            )
        self.assertEqual(catalog["unhealthy"], [])
        self.assertEqual(state["servers"][SECOND]["consecutiveFailures"], 1)

    def test_all_failed_round_freezes_marks_counts_and_reliable_timestamp(self):
        catalog = directory()
        catalog["checkedAt"] = "2026-12-11T00:00:00Z"
        catalog["unhealthy"] = [SECOND]
        state = {
            "version": 1,
            "servers": {
                FIRST: {"consecutiveFailures": 2},
                SECOND: {"consecutiveFailures": 3},
            },
        }
        for _ in range(5):
            updated, state, summary = health.check_directory(
                catalog, state, probe=probe_with_failed(FIRST, SECOND), now=NOW,
            )
            self.assertEqual(updated, catalog)
            self.assertEqual(state["servers"][FIRST]["consecutiveFailures"], 2)
            self.assertEqual(state["servers"][SECOND]["consecutiveFailures"], 3)
            self.assertFalse(state["reliableRound"])
            self.assertFalse(summary["marksUpdated"])

    def test_manual_order_metadata_and_removed_servers_are_preserved(self):
        catalog = directory([THIRD, FIRST])
        catalog["maintainerNote"] = "manual value"
        state = {
            "version": 1,
            "servers": {
                FIRST: {"consecutiveFailures": 2},
                SECOND: {"consecutiveFailures": 3},
                THIRD: {"consecutiveFailures": 2},
            },
        }
        original = deepcopy(catalog)
        updated, state, _ = health.check_directory(
            catalog, state, probe=probe_with_failed(THIRD), now=NOW,
        )
        self.assertEqual(catalog, original)
        self.assertEqual(updated["servers"], [THIRD, FIRST])
        self.assertEqual(updated["maintainerNote"], "manual value")
        self.assertEqual(updated["unhealthy"], [THIRD])
        self.assertEqual(list(state["servers"]), [THIRD, FIRST])

    def test_empty_directory_does_not_probe_or_add_servers(self):
        def unexpected_probe(_):
            self.fail("An empty directory must not trigger network calls")

        updated, state, summary = health.check_directory(
            directory([]), empty_state(), probe=unexpected_probe, now=NOW,
        )
        self.assertEqual(updated, directory([]))
        self.assertEqual(state["servers"], {})
        self.assertEqual(summary["total"], 0)
        self.assertNotIn("checkedAt", updated)

    def test_failure_count_is_bounded(self):
        state = {
            "version": 1,
            "servers": {SECOND: {"consecutiveFailures": 100}},
        }
        updated, state, _ = health.check_directory(
            directory(), state, probe=probe_with_failed(SECOND), now=NOW,
        )
        self.assertEqual(state["servers"][SECOND]["consecutiveFailures"], 3)
        self.assertEqual(updated["unhealthy"], [SECOND])


class DirectoryValidationTest(unittest.TestCase):
    def test_accepts_local_snapshot_and_normalizes_https_root(self):
        root = Path(__file__).resolve().parents[2]
        catalog = json.loads((root / "config/sponsorblock.json").read_text())
        self.assertEqual(len(health.validate_catalog(catalog)), 4)
        self.assertEqual(
            health.normalize_url("https://EXAMPLE.com:443/base/"),
            "https://example.com/base",
        )

    def test_invalid_schema_cannot_be_applied(self):
        invalid = []
        for key, value in [
            ("version", 2), ("version", True), ("timeout", 3000.5),
            ("timeout", True), ("timeout", 499), ("timeout", 10001),
            ("servers", "https://example.com"),
            ("servers", [f"https://host{i}.example" for i in range(33)]),
            ("servers", [FIRST, FIRST + "/"]),
            ("unhealthy", [THIRD]), ("unhealthy", "bad"),
        ]:
            document = directory()
            document[key] = value
            invalid.append(document)
        for document in invalid:
            with self.subTest(document=document), self.assertRaises(ValueError):
                health.validate_catalog(document)

    def test_invalid_urls_are_rejected(self):
        for value in [
            "http://example.com", "https://user:password@example.com",
            "https://example.com?a=1", "https://example.com#tag",
            " https://example.com", "https://example.com/a b", "https://",
            "https://example.com:invalid", "https://example.com\\other", None,
        ]:
            with self.subTest(value=value), self.assertRaises(ValueError):
                health.normalize_url(value)

    def test_corrupt_state_is_rejected(self):
        for value in [
            {}, {"version": 2, "servers": {}}, {"version": 1, "servers": []},
            {"version": 1, "servers": {FIRST: {"consecutiveFailures": True}}},
            {"version": 1, "servers": {FIRST: {"consecutiveFailures": -1}}},
        ]:
            with self.subTest(value=value), self.assertRaises(ValueError):
                health.validate_state(value)


class PublicProbeTest(unittest.TestCase):
    def test_only_public_unauthenticated_uptime_is_requested_with_deadlines(self):
        result = subprocess.CompletedProcess([], 0, stdout=b"12345.678\n200")
        with patch.object(health.subprocess, "run", return_value=result) as run:
            self.assertEqual(health.probe_server(FIRST), health.ProbeResult(True))
        command = run.call_args.args[0]
        self.assertEqual(command[-1], FIRST + "/api/status/uptime")
        self.assertEqual(command[1], "--disable")
        self.assertEqual(command[command.index("--max-time") + 1], "3")
        self.assertEqual(command[command.index("--max-redirs") + 1], "0")
        self.assertEqual(run.call_args.kwargs["timeout"], 4)
        self.assertNotIn("--location", command)
        self.assertNotIn("--header", command)

    def test_http_errors_and_redirects_are_unhealthy(self):
        for status in (b"404", b"429", b"503", b"301"):
            result = subprocess.CompletedProcess([], 0, stdout=b"0\n" + status)
            with self.subTest(status=status), patch.object(
                health.subprocess, "run", return_value=result
            ):
                self.assertEqual(health.probe_server(FIRST).reason, "http_error")

    def test_invalid_uptime_is_unhealthy(self):
        for body in (b"nan", b"inf", b"-1", b"<html>error</html>", b"", b"\xff"):
            result = subprocess.CompletedProcess([], 0, stdout=body + b"\n200")
            with self.subTest(body=body), patch.object(
                health.subprocess, "run", return_value=result
            ):
                self.assertEqual(health.probe_server(FIRST).reason, "invalid_response")

    def test_timeout_and_transport_errors_are_unhealthy(self):
        for code, reason in [(28, "timeout"), (6, "connection_error"), (60, "connection_error")]:
            result = subprocess.CompletedProcess([], code, stdout=b"\n000")
            with self.subTest(code=code), patch.object(
                health.subprocess, "run", return_value=result
            ):
                self.assertEqual(health.probe_server(FIRST).reason, reason)
        with patch.object(
            health.subprocess, "run", side_effect=subprocess.TimeoutExpired([], 4)
        ):
            self.assertEqual(health.probe_server(FIRST).reason, "timeout")


class CommandLineTest(unittest.TestCase):
    def test_updates_only_given_files_and_check_only_does_not_write(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            catalog_path, state_path = root / "directory.json", root / "state.json"
            catalog_path.write_text(json.dumps(directory()))
            original = catalog_path.read_bytes()
            response = subprocess.CompletedProcess([], 0, stdout=b"123\n200")
            arguments = ["--catalog", str(catalog_path), "--state", str(state_path)]
            with patch.object(health.subprocess, "run", return_value=response), patch(
                "sys.stdout", new_callable=io.StringIO
            ):
                self.assertEqual(health.main(arguments + ["--check-only"]), 0)
                self.assertEqual(catalog_path.read_bytes(), original)
                self.assertFalse(state_path.exists())
                self.assertEqual(health.main(arguments), 0)
            self.assertEqual(health.load_json(catalog_path)["unhealthy"], [])
            self.assertEqual(len(health.load_json(state_path)["servers"]), 2)
            self.assertEqual(sorted(path.name for path in root.iterdir()), ["directory.json", "state.json"])

    def test_invalid_directory_leaves_all_files_untouched(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            catalog_path, state_path = root / "directory.json", root / "state.json"
            catalog_path.write_text('{"version": 999}')
            with patch("sys.stderr", new_callable=io.StringIO), patch.object(
                health.subprocess, "run"
            ) as run:
                self.assertEqual(health.main([
                    "--catalog", str(catalog_path), "--state", str(state_path)
                ]), 1)
                run.assert_not_called()
            self.assertEqual(catalog_path.read_text(), '{"version": 999}')
            self.assertFalse(state_path.exists())


if __name__ == "__main__":
    unittest.main()
