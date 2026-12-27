#!/usr/bin/env python3
"""Test scripts/lib/upstream_download.py against an HTTP server on 127.0.0.1; nothing here uses the network.

The cases: 503 four times and then the bytes, always 503, 429, 404 (not tried
again), an answer that stops before its last byte, an answer that does not
come within the timeout, a refused connection, and a certificate that does
not verify (not tried again). The server counts the requests. No case waits:
the waits between the attempts are recorded instead. A Git repository on this
computer stands in for github.com, as the second source of a file that has a
commit in its address.
"""

from __future__ import annotations

import contextlib
import io
import socket
import ssl
import subprocess
import sys
import tempfile
import threading
import urllib.error
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "scripts/lib"))

import upstream_download  # noqa: E402

BODY = b"pinned upstream bytes\n"
AGENT = "wordpresshx-download-test/1"
# The answers to the requests for one path, in order; the last one repeats.
ANSWERS: dict[str, list[str]] = {
    "/recovers": ["503", "503", "503", "503", "200"],
    "/busy": ["503"],
    "/limited": ["429", "200"],
    "/missing": ["404"],
    "/cut": ["cut", "200"],
    "/slow": ["slow", "200"],
}
requests: list[tuple[str, str | None]] = []
release_slow_answers = threading.Event()
waits: list[float] = []


class Handler(BaseHTTPRequestHandler):
    def do_GET(self) -> None:
        answers = ANSWERS[self.path]
        answer = answers[min(count(self.path), len(answers) - 1)]
        requests.append((self.path, self.headers["User-Agent"]))
        if answer == "slow":
            release_slow_answers.wait(30)
            return
        self.send_response(200 if answer == "cut" else int(answer))
        self.send_header("Content-Length", str(len(BODY)))
        self.end_headers()
        self.wfile.write(BODY[:5] if answer == "cut" else BODY)

    def log_message(self, format: str, *arguments: object) -> None:
        pass


def count(path: str) -> int:
    return sum(1 for requested, _ in requests if requested == path)


def attempt(url: str, timeout: float = 30) -> tuple[bytes | Exception, str]:
    """The bytes or the error of one download, and what it wrote to stderr."""
    waits.clear()
    log = io.StringIO()
    with contextlib.redirect_stderr(log):
        try:
            return upstream_download.download(url, AGENT, timeout=timeout), log.getvalue()
        except Exception as error:
            return error, log.getvalue()


def check_git(base: str) -> None:
    """While raw.githubusercontent.com answers 503, a file at a commit comes from Git, at once."""
    with tempfile.TemporaryDirectory() as folder:
        repository = Path(folder).resolve() / "acme/pinned"
        (repository / "src").mkdir(parents=True)
        (repository / "src/a file.js").write_bytes(BODY)

        def git(*arguments: str) -> str:
            command = ["git", "-c", "user.name=test", "-c", "user.email=test@example.invalid", "-c", "commit.gpgsign=false", *arguments]
            return subprocess.run(command, cwd=repository, env=upstream_download.git_environment(), check=True, capture_output=True, text=True).stdout.strip()

        git("init", "-q")
        git("config", "uploadpack.allowFilter", "true")
        git("config", "uploadpack.allowAnySHA1InWant", "true")
        git("add", ".")
        git("commit", "-q", "--no-verify", "-m", "pinned")
        commit = git("rev-parse", "HEAD")
        upstream_download.RAW, upstream_download.GIT = f"{base}/", f"file://{folder}/"
        there, missing = f"/acme/pinned/{commit}/src/a%20file.js", f"/acme/pinned/{commit}/src/missing.js"
        ANSWERS.update({there: ["503"], missing: ["503"], "/acme/pinned/main/src/a%20file.js": ["503"]})

        result, log = attempt(base + there)
        assert result == BODY and count(there) == 1 and waits == [], (result, requests, waits)
        assert log.splitlines()[-1] == f"downloaded with git instead: {base}{there}", log

        # Git does not have it either, or the address has no commit: the attempts go on.
        for path in (missing, "/acme/pinned/main/src/a%20file.js"):
            result, _ = attempt(base + path)
            assert isinstance(result, upstream_download.DownloadError) and count(path) == 5 and len(waits) == 4, (path, result, waits)


def main() -> None:
    upstream_download.sleep = waits.append
    server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    base = f"http://127.0.0.1:{server.server_port}"

    result, log = attempt(f"{base}/recovers")
    assert result == BODY, result
    assert count("/recovers") == 5, requests
    assert log.splitlines() == [
        f"download attempt {number} of 5 failed: {base}/recovers: HTTP Error 503: Service Unavailable" for number in (1, 2, 3, 4)
    ], log
    assert waits == sorted(set(waits)) and len(waits) == 4 and 120 <= sum(waits) <= 180, f"the waits must grow and last about two minutes: {waits}"

    result, _ = attempt(f"{base}/busy")
    assert isinstance(result, upstream_download.DownloadError), result
    assert str(result) == f"download failed after 5 attempts: {base}/busy: HTTP Error 503: Service Unavailable", result
    assert count("/busy") == 5 and len(waits) == 4, (requests, waits)

    result, _ = attempt(f"{base}/limited")
    assert result == BODY and count("/limited") == 2, (result, requests)

    # The caller gets the 404 itself: genes_pin.py reads it as "no such file".
    result, log = attempt(f"{base}/missing")
    assert isinstance(result, urllib.error.HTTPError) and result.code == 404, result
    assert count("/missing") == 1 and log == "" and waits == [], (requests, log, waits)

    result, _ = attempt(f"{base}/cut")
    assert result == BODY and count("/cut") == 2, (result, requests)

    result, _ = attempt(f"{base}/slow", timeout=1)
    release_slow_answers.set()
    assert result == BODY and count("/slow") == 2, (result, requests)

    check_git(base)

    assert {agent for _, agent in requests} == {AGENT}, requests
    server.shutdown()
    server.server_close()

    # A bound socket that does not listen refuses connections and keeps its port from other programs.
    with socket.socket() as closed:
        closed.bind(("127.0.0.1", 0))
        url = f"http://127.0.0.1:{closed.getsockname()[1]}/refused"
        result, log = attempt(url)
    assert isinstance(result, upstream_download.DownloadError), result
    assert str(result).startswith(f"download failed after 5 attempts: {url}: ") and "refused" in str(result), result
    assert len(log.splitlines()) == 5, log

    refused_certificate = urllib.error.URLError(ssl.SSLCertVerificationError("certificate verify failed"))
    assert not upstream_download.can_pass(refused_certificate)
    assert upstream_download.can_pass(urllib.error.URLError(socket.gaierror("temporary failure in name resolution")))

    print("upstream_download.py check passed: 503 then bytes, always 503, 429, 404, cut answer, timeout, refused connection, certificate, git")


if __name__ == "__main__":
    main()
