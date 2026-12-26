"""Download one upstream file, and try again when the error can pass.

A check script that needs a pinned upstream file calls download() and then
compares the bytes with its pin itself. Only the download is tried again:
five attempts in all, with waits that grow, about two minutes together.
raw.githubusercontent.com answered 503 for longer than 20 seconds in two CI
jobs on 2026-12-25. An error that another attempt cannot change (a 404, a
certificate that does not verify) is raised at once.

Never request a WordPress that a test runs through this: that is a test, and a
test that passes only on a second try is flaky.
"""

from __future__ import annotations

import http.client
import ssl
import sys
import urllib.error
import urllib.request
from time import sleep

# The seconds before each further attempt.
WAITS = (10, 20, 40, 60)
ATTEMPTS = len(WAITS) + 1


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
            if attempt == ATTEMPTS:
                raise DownloadError(f"download failed after {ATTEMPTS} attempts: {url}: {error}") from error
        sleep(WAITS[attempt - 1])
        attempt += 1
