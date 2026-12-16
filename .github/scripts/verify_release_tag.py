"""Refuse to publish binaries to a tag for a different source commit."""

import os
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


if __name__ == "__main__":
    try:
        verify_tag(os.environ["RELEASE_TAG"], os.environ["GITHUB_SHA"])
    except (KeyError, ValueError, subprocess.CalledProcessError) as error:
        print(f"Release source verification failed: {error}", file=sys.stderr)
        sys.exit(1)
