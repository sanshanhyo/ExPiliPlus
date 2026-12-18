"""Reject new analyzer diagnostics by path, severity and rule.

Run after the pinned Flutter and UI patches. To ratchet the budget down after
fixing warnings, run with --update and review diagnostics.json in the diff.
"""
import argparse
from collections import Counter
import json
from pathlib import Path
import subprocess
import sys

BASELINE = Path(__file__).with_name("diagnostics.json")


def counts(output, root):
    by_file = {}
    for line in output.splitlines():
        if not line.strip():
            continue
        fields = line.split("|", 7)
        if len(fields) != 8 or fields[0] not in ("INFO", "WARNING", "ERROR"):
            raise ValueError(f"Unknown Dart analyzer output: {line}")
        severity, _, code, path = fields[:4]
        if severity == "ERROR":
            raise ValueError(line)
        name = Path(path).resolve().relative_to(root.resolve()).as_posix()
        by_file.setdefault(name, Counter())[f"{severity}/{code}"] += 1
    return by_file


def regressions(current, baseline):
    for name in sorted(current):
        for rule, value in sorted(current[name].items()):
            allowed = baseline.get(name, {}).get(rule, 0)
            if value > allowed:
                yield f"{name}: {rule}: {allowed} -> {value}"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--update", action="store_true")
    args = parser.parse_args()
    result = subprocess.run(
        ["dart", "analyze", "--format=machine", "--no-fatal-warnings",
         "lib", "test", "integration_test"],
        stdout=subprocess.PIPE, text=True,
    )
    if result.returncode:
        print(result.stdout, file=sys.stderr)
        return result.returncode
    current = counts(result.stdout, Path.cwd())
    if args.update:
        BASELINE.write_text(json.dumps(current, indent=2, sort_keys=True) + "\n",
                            encoding="utf-8")
        return 0
    failures = list(regressions(current, json.loads(BASELINE.read_text(encoding="utf-8"))))
    if failures:
        print("New analyzer diagnostics:", *failures, sep="\n", file=sys.stderr)
        return 1
    print(f"Analyzer budget passed ({sum(sum(c.values()) for c in current.values())} diagnostics).")
    return 0


if __name__ == "__main__":
    sys.exit(main())
