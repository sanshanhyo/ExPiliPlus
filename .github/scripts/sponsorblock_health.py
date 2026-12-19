"""Check the public SponsorBlock directory without deleting configured servers."""

from __future__ import annotations

import argparse
from concurrent.futures import ThreadPoolExecutor
from dataclasses import dataclass
from datetime import datetime, timezone
import json
import math
from pathlib import Path
import subprocess
import sys
import tempfile
from typing import Callable
from urllib.parse import urlsplit, urlunsplit


MAX_SERVERS = 32
FAILURE_THRESHOLD = 3
PROBE_TIMEOUT_SECONDS = 3


@dataclass(frozen=True)
class ProbeResult:
    healthy: bool
    reason: str = ""


def normalize_url(value: object) -> str:
    if not isinstance(value, str) or any(char.isspace() for char in value):
        raise ValueError("Server addresses must be HTTPS URLs without whitespace")
    try:
        parsed = urlsplit(value)
        port = parsed.port
    except ValueError as error:
        raise ValueError("Invalid server address") from error
    if (
        parsed.scheme != "https"
        or not parsed.hostname
        or parsed.username is not None
        or parsed.password is not None
        or parsed.query
        or parsed.fragment
        or "\\" in value
    ):
        raise ValueError("Server addresses must be HTTPS URLs without credentials")
    host = parsed.hostname.lower()
    if ":" in host:
        host = f"[{host}]"
    authority = host if port in (None, 443) else f"{host}:{port}"
    return urlunsplit(("https", authority, parsed.path.rstrip("/"), "", ""))


def validate_catalog(catalog: object) -> list[str]:
    if not isinstance(catalog, dict) or type(catalog.get("version")) is not int:
        raise ValueError("Directory version must be integer 1")
    if catalog["version"] != 1:
        raise ValueError("Unsupported directory version")
    timeout = catalog.get("timeout")
    if type(timeout) is not int or not 500 <= timeout <= 10000:
        raise ValueError("Directory timeout must be an integer from 500 to 10000")
    values = catalog.get("servers")
    if not isinstance(values, list) or len(values) > MAX_SERVERS:
        raise ValueError(f"Directory must contain at most {MAX_SERVERS} servers")
    servers = [normalize_url(value) for value in values]
    if len(set(servers)) != len(servers):
        raise ValueError("Directory contains duplicate server addresses")
    unhealthy = catalog.get("unhealthy", [])
    if not isinstance(unhealthy, list):
        raise ValueError("Directory unhealthy must be a list")
    if any(normalize_url(value) not in servers for value in unhealthy):
        raise ValueError("Unhealthy addresses must exist in servers")
    return servers


def validate_state(state: object) -> dict:
    if (
        not isinstance(state, dict)
        or type(state.get("version")) is not int
        or state["version"] != 1
        or not isinstance(state.get("servers"), dict)
    ):
        raise ValueError("Invalid health state")
    for address, record in state["servers"].items():
        normalize_url(address)
        if not isinstance(record, dict):
            raise ValueError("Invalid health state record")
        failures = record.get("consecutiveFailures", 0)
        if type(failures) is not int or failures < 0:
            raise ValueError("Invalid consecutive failure count")
    return state


def probe_server(server: str) -> ProbeResult:
    # curl's overall deadline also bounds slow response bodies. The outer process
    # timeout covers a stuck curl process, independently of socket timeouts.
    command = [
        "curl", "--disable", "--silent", "--show-error",
        "--proto", "=https", "--connect-timeout", str(PROBE_TIMEOUT_SECONDS),
        "--max-time", str(PROBE_TIMEOUT_SECONDS), "--max-filesize", "256",
        "--max-redirs", "0", "--write-out", "\n%{http_code}",
        "--url", f"{server}/api/status/uptime",
    ]
    try:
        completed = subprocess.run(
            command, capture_output=True, timeout=PROBE_TIMEOUT_SECONDS + 1,
            check=False,
        )
    except subprocess.TimeoutExpired:
        return ProbeResult(False, "timeout")
    except OSError:
        return ProbeResult(False, "probe_unavailable")
    if completed.returncode:
        return ProbeResult(
            False, "timeout" if completed.returncode == 28 else "connection_error"
        )
    try:
        body, status = completed.stdout.rsplit(b"\n", 1)
        if status != b"200":
            return ProbeResult(False, "http_error")
        # Match the client's uptime contract. Do not retain response contents.
        uptime = float(body.decode("ascii").strip())
        if not math.isfinite(uptime) or uptime < 0:
            return ProbeResult(False, "invalid_response")
    except (UnicodeDecodeError, ValueError):
        return ProbeResult(False, "invalid_response")
    return ProbeResult(True)


def check_directory(
    catalog: dict,
    state: dict,
    *,
    probe: Callable[[str], ProbeResult] = probe_server,
    now: datetime | None = None,
) -> tuple[dict, dict, dict]:
    servers = validate_catalog(catalog)
    validate_state(state)
    checked_at = (now or datetime.now(timezone.utc)).astimezone(timezone.utc)
    timestamp = checked_at.isoformat(timespec="seconds").replace("+00:00", "Z")
    with ThreadPoolExecutor(max_workers=4) as executor:
        results = dict(zip(servers, executor.map(probe, servers)))
    any_healthy = any(result.healthy for result in results.values())
    updated = dict(catalog)
    unhealthy = {normalize_url(value) for value in catalog.get("unhealthy", [])}
    records = {}
    for server, result in results.items():
        previous = state["servers"].get(server, {})
        failures = previous.get("consecutiveFailures", 0)
        record = dict(previous)
        if any_healthy:
            failures = 0 if result.healthy else min(failures + 1, FAILURE_THRESHOLD)
            if result.healthy:
                unhealthy.discard(server)
            elif failures >= FAILURE_THRESHOLD:
                unhealthy.add(server)
        record.update(
            consecutiveFailures=failures,
            lastCheckedAt=timestamp,
            lastError=None if result.healthy else result.reason,
        )
        if result.healthy:
            record["lastSuccessAt"] = timestamp
        records[server] = record
    # A runner-wide DNS or connectivity problem must not quarantine every node.
    # Keep the last reliable timestamp too, so clients can expire stale marks.
    if any_healthy:
        updated["unhealthy"] = [server for server in servers if server in unhealthy]
        updated["checkedAt"] = timestamp
    next_state = {
        "version": 1,
        "checkedAt": timestamp,
        "reliableRound": any_healthy,
        "servers": records,
    }
    summary = {
        "checkedAt": timestamp,
        "healthy": sum(result.healthy for result in results.values()),
        "total": len(servers),
        "marksUpdated": any_healthy,
        "unhealthy": updated.get("unhealthy", []),
        "results": {
            server: "ok" if result.healthy else result.reason
            for server, result in results.items()
        },
    }
    return updated, next_state, summary


def load_json(path: Path, *, missing: dict | None = None) -> dict:
    if not path.exists() and missing is not None:
        return missing
    if path.stat().st_size > 65536:
        raise ValueError(f"JSON file is too large: {path}")
    with path.open(encoding="utf-8") as source:
        return json.load(source)


def write_json(path: Path, value: dict) -> None:
    content = json.dumps(value, ensure_ascii=False, indent=2) + "\n"
    if path.exists() and path.read_text(encoding="utf-8") == content:
        return
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(
        "w", encoding="utf-8", dir=path.parent, delete=False
    ) as temporary:
        temporary.write(content)
        temporary_path = Path(temporary.name)
    temporary_path.replace(path)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--catalog", type=Path, default=Path("config/sponsorblock.json"))
    parser.add_argument(
        "--state", type=Path, default=Path("config/sponsorblock-health.json")
    )
    parser.add_argument("--check-only", action="store_true")
    args = parser.parse_args(argv)
    try:
        catalog = load_json(args.catalog)
        state = load_json(args.state, missing={"version": 1, "servers": {}})
        updated, next_state, summary = check_directory(catalog, state)
        if not args.check_only:
            write_json(args.catalog, updated)
            write_json(args.state, next_state)
    except (OSError, ValueError) as error:
        print(f"SponsorBlock directory check failed: {error}", file=sys.stderr)
        return 1
    print(json.dumps(summary, ensure_ascii=False, indent=2))
    if summary["total"] and not summary["marksUpdated"]:
        print("All probes failed; existing health marks and failure counts retained.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
