"""Keep fixture Git repositories away from the surrounding checkout.

Git exports repository-local variables such as GIT_DIR and GIT_INDEX_FILE to
hooks. From a linked worktree they are absolute paths. A test that then runs
`git init` in a temporary directory re-initialises the real repository instead,
and `git config` writes to its shared .git/config. In August 2026 that gave 91
real commits the fixture author "ADR-017 Fixture".

Call isolate() once, before a test creates or commits to a repository. It removes
every repository-local variable from this process's environment (so child
processes inherit a clean one) and sets the fixture identity through Git's
author/committer variables, so no test ever needs `git config user.*`.
"""

from __future__ import annotations

import os
import subprocess


def local_variable_names() -> list[str]:
    """Return the variables Git treats as repository-local (GIT_DIR, ...)."""
    output = subprocess.run(
        ["git", "rev-parse", "--local-env-vars"],
        text=True,
        capture_output=True,
        check=True,
    ).stdout
    return output.split()


def drop_local_variables() -> None:
    """Remove GIT_DIR and the other repository-local variables from os.environ."""
    for variable in local_variable_names():
        os.environ.pop(variable, None)


def isolate(name: str, email: str) -> None:
    drop_local_variables()
    for role in ("AUTHOR", "COMMITTER"):
        os.environ[f"GIT_{role}_NAME"] = name
        os.environ[f"GIT_{role}_EMAIL"] = email
