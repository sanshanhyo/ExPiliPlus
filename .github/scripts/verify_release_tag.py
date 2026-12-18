"""Refuse to publish binaries to a tag for a different source commit."""

import json
import os
from pathlib import Path
import re
import subprocess
import sys


def verify_tag(tag, commit, remote="origin"):
    subprocess.run(["git", "check-ref-format", f"refs/tags/{tag}"], check=True)
    result = subprocess.run(
        ["git", "ls-remote", "--tags", remote,
         f"refs/tags/{tag}", f"refs/tags/{tag}^{{}}"],
        check=True, capture_output=True, text=True,
    )
    refs = dict(line.split()[::-1] for line in result.stdout.splitlines())
    # Annotated tags have a separate tag object, so compare the peeled commit.
    target = refs.get(f"refs/tags/{tag}^{{}}", refs.get(f"refs/tags/{tag}"))
    if target is not None and target != commit:
        raise ValueError(f"Release tag {tag} points to {target}, build uses {commit}")


def verify_metadata(tag, commit, pubspec, metadata, prior_codes):
    version = re.findall(r"^version:\s*(\d+\.\d+\.\d+(?:-[\w.-]+)?)\+([1-9]\d*)\s*$",
                         pubspec, re.MULTILINE)
    if len(version) != 1:
        raise ValueError("Expected one version and positive build number")
    name, build = version[0]
    if (tag != "v" + name or metadata.get("pili.name") != name or
            metadata.get("pili.code") != int(build) or
            metadata.get("pili.hash") != commit or metadata.get("pili.release") is not True):
        raise ValueError("Release tag, source, and generated build metadata must agree")
    previous = max(prior_codes, default=0)
    if int(build) <= previous:
        raise ValueError(f"Increase pubspec.yaml build number beyond {previous}")


def previous_build_codes(tag):
    # All release jobs fetch the full history. Older releases substituted the
    # commit count at build time, while newer releases keep the pubspec value.
    def git(*args):
        return subprocess.check_output(["git", *args], text=True).strip()

    if git("rev-parse", "--is-shallow-repository") != "false":
        raise ValueError("Release checks require full git history")
    for previous in git("tag", "--list", "v[0-9]*").splitlines():
        if previous == tag or not re.fullmatch(r"v\d+\.\d+\.\d+(?:-[\w.-]+)?", previous):
            continue
        ref = f"refs/tags/{previous}"
        manifest = git("show", f"{ref}:pubspec.yaml")
        version = re.search(r"^version:\s*[^+\s]+\+(\d+)\s*$", manifest, re.MULTILINE)
        if version:
            yield int(version[1])
        yield int(git("rev-list", "--count", ref))


if __name__ == "__main__":
    try:
        tag, commit = os.environ["RELEASE_TAG"], os.environ["GITHUB_SHA"]
        verify_tag(tag, commit)
        verify_metadata(
            tag, commit,
            Path("pubspec.yaml").read_text(encoding="utf-8"),
            json.loads(Path("pili_release.json").read_text(encoding="utf-8-sig")),
            previous_build_codes(tag),
        )
    except (KeyError, ValueError, subprocess.CalledProcessError) as error:
        print(f"Release source verification failed: {error}", file=sys.stderr)
        sys.exit(1)
