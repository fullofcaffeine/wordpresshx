"""Download one upstream file, and try again when the error can pass.

A check script that needs a pinned upstream file calls download() and then
compares the bytes with its pin itself. Only the download is tried again:
five attempts in all, with waits that grow, about two minutes together.
raw.githubusercontent.com answered 503 for longer than 20 seconds in two CI
jobs on 2026-12-25. An error that another attempt cannot change (a 404, a
certificate that does not verify) is raised at once.

A file of a GitHub repository at a commit has a second source: Git, which
another service of GitHub answers. It is asked after each failed attempt. On
2026-12-26 raw.githubusercontent.com answered 503 for all five attempts, which
stopped a CI job, while Git gave the same file in seconds.

Never request a WordPress that a test runs through this: that is a test, and a
test that passes only on a second try is flaky.
"""

from __future__ import annotations

import atexit
import http.client
import os
import re
import ssl
import subprocess
import sys
import tempfile
import urllib.error
import urllib.parse
import urllib.request
from time import sleep

# The seconds before each further attempt.
WAITS = (10, 20, 40, 60)
ATTEMPTS = len(WAITS) + 1
RAW = "https://raw.githubusercontent.com/"
GIT = "https://github.com/"
# The folder of the repository that holds each commit that was asked for, for the next file of the same commit.
commits: dict[tuple[str, str], str] = {}


class DownloadError(Exception):
    """Every attempt failed; the message names the URL and the last error."""


def can_pass(error: Exception) -> bool:
    """Whether another attempt can succeed: HTTP 429 and 5xx, timeouts, and connection and DNS errors."""
    if isinstance(error, urllib.error.HTTPError):
        return error.code == 429 or error.code >= 500
    cause = error.reason if isinstance(error, urllib.error.URLError) else error
    if isinstance(cause, ssl.SSLCertVerificationError):
        return False
    # Timeouts, refused or reset connections and DNS errors are all OSErrors;
    # IncompleteRead is a connection that ended before the last byte.
    return isinstance(cause, (OSError, http.client.IncompleteRead))


def git_environment() -> dict[str, str]:
    """Without the variables of a Git command that runs this script, such as a commit with its hook: they name its repository."""
    return {name: value for name, value in os.environ.items() if not name.startswith("GIT_")} | {"GIT_TERMINAL_PROMPT": "0"}


def from_git(url: str, timeout: float) -> bytes | None:
    """The bytes of a file at a commit of a GitHub repository, or None when the address names no commit or Git does not have it."""
    address = re.fullmatch(re.escape(RAW) + r"([^/]+/[^/]+)/([0-9a-f]{40})/(.+)", url)
    if address is None:
        return None
    repository, commit, path = address[1], address[2], urllib.parse.unquote(address[3])

    def git(*arguments: str) -> bytes:
        return subprocess.run(["git", *arguments], env=git_environment(), check=True, capture_output=True, timeout=timeout).stdout

    try:
        folder = commits.get((repository, commit))
        if folder is None:
            temporary = tempfile.TemporaryDirectory(prefix="upstream-download-")
            atexit.register(temporary.cleanup)
            folder = temporary.name
            git("init", "-q", folder)
            git("-C", folder, "remote", "add", "origin", GIT + repository)
            # Only the names of the files; cat-file then fetches the one file.
            git("-C", folder, "fetch", "-q", "--depth", "1", "--filter=blob:none", "origin", commit)
            commits[repository, commit] = folder
        return git("-C", folder, "cat-file", "blob", f"{commit}:{path}")
    except (OSError, subprocess.SubprocessError):
        return None


def download(url: str, user_agent: str | None = None, *, timeout: float) -> bytes:
    """The bytes at url. timeout limits each wait for the server, in seconds, not the whole download."""
    request = urllib.request.Request(url, headers={"User-Agent": user_agent} if user_agent else {})
    attempt = 1
    while True:
        try:
            with urllib.request.urlopen(request, timeout=timeout) as response:
                return response.read()
        except (OSError, http.client.IncompleteRead) as error:
            if not can_pass(error):
                raise
            print(f"download attempt {attempt} of {ATTEMPTS} failed: {url}: {error}", file=sys.stderr)
            data = from_git(url, timeout)
            if data is not None:
                print(f"downloaded with git instead: {url}", file=sys.stderr)
                return data
            if attempt == ATTEMPTS:
                raise DownloadError(f"download failed after {ATTEMPTS} attempts: {url}: {error}") from error
        sleep(WAITS[attempt - 1])
        attempt += 1
