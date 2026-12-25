"""Download one upstream file, and try again when the error can pass.

A check script that needs a pinned upstream file calls download() and then
compares the bytes with its pin itself. Only the download is tried again:
three attempts in all with a short fixed wait, as scripts/ci/fetch.sh does for
shell commands. An error that another attempt cannot change (a 404, a
certificate that does not verify) is raised at once.

Never request a WordPress that a test runs through this: that is a test, and a
test that passes only on a second try is flaky.
"""

from __future__ import annotations

import http.client
import ssl
import sys
import time
import urllib.error
import urllib.request

ATTEMPTS = 3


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


def download(url: str, user_agent: str | None = None, *, timeout: float, wait_seconds: float = 10) -> bytes:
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
        attempt += 1
        time.sleep(wait_seconds)
