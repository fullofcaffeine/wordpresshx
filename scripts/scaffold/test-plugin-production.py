#!/usr/bin/env python3
"""Prove the generated Haxe plugin through check/build and native PHP consumers."""

from __future__ import annotations

import contextlib
import hashlib
import http.cookiejar
import importlib.util
import json
import os
import queue
import re
import shutil
import signal
import socket
import stat
import statistics
import subprocess
import sys
import tempfile
import threading
import time
import urllib.error
import urllib.parse
import urllib.request
import zipfile
from pathlib import Path
from typing import Callable, NamedTuple, Sequence, TypeVar


ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "scripts/lib"))
from parallel_checks import run_checks  # noqa: E402

PHP_IMAGES = (
    "docker.io/library/php@sha256:620a6b9f4d4feef2210026172570465e9d0c1de79766418d3affd09190a7fda5",
    "docker.io/library/php@sha256:6d4c0213d8e0ef5bfdbd1fb355ae33a36c203b0ea91c9996c15db11def0f1367",
)
FORBIDDEN_HAXE = ("Dynamic", "Any", "cast", "Reflect", "untyped")
PHP_QUALITY_POLICY_FILES = (
    "composer.json",
    "composer.lock",
    "phpcs-compat-private.xml",
    "phpcs-compat.xml",
    "phpcs-public.xml",
    "phpstan-private.neon",
    "phpstan-public.neon",
    "run.php",
    "toolchain.json",
    "wordpress-compat.stub",
)
PHP_QUALITY_TOOLS = (
    {"id": "composer", "version": "2.10.2"},
    {"id": "php-stubs/wordpress-stubs", "version": "7.0.0"},
    {"id": "phpcompatibility/phpcompatibility-wp", "version": "2.1.8"},
    {"id": "phpstan/phpstan", "version": "2.2.5"},
    {"id": "squizlabs/php_codesniffer", "version": "3.13.6"},
    {"id": "wp-coding-standards/wpcs", "version": "3.4.1"},
)
WORDPRESS_STUBS_SHA256 = (
    "1fa69deee70f8a1be7e3a0498327ca16e36ee2b5c243a5b2ab1926bec456fd44"
)


def load_project_cli_contract():
    """scripts/project-cli/test-contract.py, for its ClosedSchemaValidator."""
    spec = importlib.util.spec_from_file_location(
        "project_cli_contract", ROOT / "scripts/project-cli/test-contract.py"
    )
    assert spec is not None and spec.loader is not None
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


# Every JSON event that Runtime.command and DevSession read from wphx must pass the
# closed event schema and the event checks of scripts/project-cli/test-contract.py.
CONTRACT = load_project_cli_contract()
EVENT_VALIDATOR = CONTRACT.ClosedSchemaValidator(
    json.loads((ROOT / "schemas/cli-event.schema.json").read_text())
)


def load_warm_server():
    """packages/cli/scripts/test-warm-server.py, for reap_compile_servers."""
    spec = importlib.util.spec_from_file_location("warm_server", ROOT / "packages/cli/scripts/test-warm-server.py")
    assert spec is not None and spec.loader is not None
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


WARM = load_warm_server()


def machine_roots(project: Path) -> tuple[str, ...]:
    """Folders of this machine that no JSON event may name: the home folder and the project."""
    return (str(Path.home()), str(project), str(project.resolve()))


def canonical(value: object) -> bytes:
    return (json.dumps(value, sort_keys=True, separators=(",", ":")) + "\n").encode()


def snapshot(root: Path) -> dict[str, tuple[str, int, bytes | str]]:
    result: dict[str, tuple[str, int, bytes | str]] = {}
    for path in sorted(root.rglob("*")):
        relative = path.relative_to(root).as_posix()
        metadata = path.lstat()
        mode = stat.S_IMODE(metadata.st_mode)
        if stat.S_ISLNK(metadata.st_mode):
            result[relative] = ("link", mode, os.readlink(path))
        elif stat.S_ISREG(metadata.st_mode):
            result[relative] = ("file", mode, path.read_bytes())
        elif stat.S_ISDIR(metadata.st_mode):
            result[relative] = ("directory", mode, "")
        else:
            result[relative] = ("special", mode, "")
    return result


def output_snapshot(project: Path) -> dict[str, tuple[str, int, bytes | str]]:
    result: dict[str, tuple[str, int, bytes | str]] = {}
    for root_name in ("build", "dist"):
        root = project / root_name
        for path, value in snapshot(root).items():
            result[f"{root_name}/{path}"] = value
    return result


Case = TypeVar("Case")
Result = TypeVar("Result")


def on_project_copies(project: Path, cases: Sequence[Case], check: Callable[[Path, Case], Result]) -> list[Result]:
    """Run check(copy, case) for every case and return the results in the order of the cases.

    A check that edits the sources and builds needs a project of its own, so
    each processor gets a copy of the built project and takes the next case
    when it is done with one. `check` must write every file that the case
    before it may have changed. Every failed check is reported.
    """
    workers = min(len(cases), os.cpu_count() or 1)
    copies: queue.SimpleQueue[Path] = queue.SimpleQueue()

    def run(case: Case) -> Result:
        copy = copies.get()
        try:
            return check(copy, case)
        finally:
            copies.put(copy)

    with tempfile.TemporaryDirectory(prefix="wordpresshx-project-copies-") as raw:
        for number in range(workers):
            copies.put(Path(shutil.copytree(project, Path(raw) / str(number) / project.name, symlinks=True)))
        return run_checks([lambda case=case: run(case) for case in cases])


def assert_public_plugin_permissions(plugin: Path) -> None:
    for path in (plugin, *sorted(plugin.rglob("*"))):
        metadata = path.lstat()
        assert not stat.S_ISLNK(metadata.st_mode), path
        expected = 0o755 if stat.S_ISDIR(metadata.st_mode) else 0o644
        assert stat.S_ISDIR(metadata.st_mode) or stat.S_ISREG(metadata.st_mode), path
        assert stat.S_IMODE(metadata.st_mode) == expected, path


def license_sections(text: str) -> list[tuple[str, str]]:
    """The projects that a plugin's or theme's license file names, in its order: the lines of the title, and the text."""
    parts = text.split("\n" + "=" * 80 + "\n")
    return list(zip(parts[1::2], parts[2::2], strict=True))


def assert_license_file(folder: Path, name: str, expected: dict[str, tuple[str, str]]) -> None:
    """The file names the author's own license, and exactly the `expected` projects: the license, and how its text begins."""
    text = (folder / "third-party-licenses.txt").read_text()
    assert text.startswith(
        f"{name}\nLicense: GPL-2.0-or-later\n\nIt contains code from the projects below, each under its own license.\n\n"
    ), text[:300]
    found = {}
    for title, body in license_sections(text):
        project, license, *_ = title.split("\n")
        # An npm package has its version in the title; the lock file names it.
        found[re.sub(r" \d+\.\d+\.\d+$", "", project)] = (license, body.strip())
    assert list(found) == list(expected), list(found)
    for project, (license, beginning) in expected.items():
        assert found[project][0] == f"License: {license}" and found[project][1].startswith(beginning), (project, found[project][0], found[project][1][:200])
    assert found["WordPressHx"][1] == (ROOT / "LICENSE").read_text().strip(), "the text of the GPL is not complete"


def exact_environment() -> dict[str, str]:
    candidates: list[Path] = []
    configured = os.environ.get("WORDPRESSHX_EXACT_NODE_DIR")
    if configured:
        candidates.append(Path(configured))
    candidates.append(Path.home() / ".nvm/versions/node/v22.17.0/bin")
    discovered = shutil.which("node")
    if discovered:
        candidates.append(Path(discovered).resolve().parent)
    exact: Path | None = None
    for candidate in candidates:
        node = candidate / "node"
        npm = candidate / "npm"
        if not node.is_file() or not npm.exists():
            continue
        node_version = subprocess.run(
            [str(node), "--version"], text=True, capture_output=True, check=True
        ).stdout.strip()
        npm_version = subprocess.run(
            [str(npm), "--version"], text=True, capture_output=True, check=True
        ).stdout.strip()
        if node_version == "v22.17.0" and npm_version == "10.9.2":
            exact = candidate
            break
    if exact is None:
        raise AssertionError("the real Node 22.17.0/npm 10.9.2 toolchain is required")
    environment = os.environ.copy()
    environment["PATH"] = str(exact) + os.pathsep + environment["PATH"]
    return environment


class Runtime:
    def __init__(self, runtime_root: Path, environment: dict[str, str], entry: str = "index.js") -> None:
        self.entry = runtime_root.resolve() / entry
        self.environment = environment
        self.positive = 0
        self.negative = 0
        self.no_write = 0

    def invoke(self, arguments: list[str], expected: int = 0) -> subprocess.CompletedProcess[str]:
        result = subprocess.run(
            ["node", str(self.entry), *arguments],
            text=True,
            capture_output=True,
            check=False,
            env=self.environment,
        )
        if result.returncode != expected:
            raise AssertionError(
                f"{' '.join(arguments)} exited {result.returncode}, expected {expected}\n"
                f"stdout:\n{result.stdout}\nstderr:\n{result.stderr}"
            )
        if expected == 0:
            self.positive += 1
        else:
            self.negative += 1
        return result

    def scaffold(self, arguments: list[str], expected: int = 0) -> dict[str, object]:
        result = self.invoke([*arguments, "--json"], expected)
        stream = result.stdout if expected == 0 else result.stderr
        assert stream.endswith("\n") and len(stream.splitlines()) == 1
        value = json.loads(stream)
        assert stream.encode() == canonical(value)
        return value

    def command(
        self,
        project: Path,
        command: str,
        *options: str,
        expected: int = 0,
    ) -> list[dict[str, object]]:
        result = self.invoke(
            [command, "--project", str(project), *options, "--json"], expected
        )
        documents = [json.loads(line) for line in result.stdout.splitlines()]
        for line, value in zip(result.stdout.splitlines(keepends=True), documents):
            assert line.encode() == canonical(value)
        try:
            CONTRACT.validate_cli_run(
                documents,
                EVENT_VALIDATOR,
                exit_code=expected,
                machine_roots=machine_roots(project),
            )
        except CONTRACT.ContractError as error:
            raise AssertionError(
                f"wphx {command} --json: {error}\nstdout:\n{result.stdout}"
            ) from None
        return documents


class DevSession:
    def __init__(
        self, runtime: Runtime, project: Path, *, services: bool = False, fresh: bool = False
    ) -> None:
        self.events: list[dict[str, object]] = []
        self.stdout_lines: list[str] = []
        self.stderr_lines: list[str] = []
        # Why each stdout line that is not a valid event fails the event contract.
        self.invalid: list[str] = []
        self.roots = machine_roots(project)
        self.project = project
        self.updates: queue.Queue[None] = queue.Queue()
        arguments = ["node", str(runtime.entry), "dev"]
        if not services:
            arguments.append("--services=none")
        if fresh:
            arguments.append("--fresh")
        arguments.extend(["--project", str(project), "--json"])
        self.process = subprocess.Popen(
            arguments,
            text=True,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            bufsize=1,
            env=runtime.environment,
            # Its own process group, as a shell's job: hang_up signals the whole group.
            start_new_session=True,
        )
        assert self.process.stdout is not None
        assert self.process.stderr is not None
        self.stdout_thread = threading.Thread(
            target=self._read_stdout, args=(self.process.stdout,), daemon=True
        )
        self.stderr_thread = threading.Thread(
            target=self._read_stderr, args=(self.process.stderr,), daemon=True
        )
        self.stdout_thread.start()
        self.stderr_thread.start()

    def _read_stdout(self, stream) -> None:
        for line in stream:
            self.stdout_lines.append(line)
            value = json.loads(line)
            assert line.encode() == canonical(value)
            try:
                CONTRACT.validate_cli_event(
                    value, EVENT_VALIDATOR, f"stdout line {len(self.stdout_lines)}", self.roots
                )
            except CONTRACT.ContractError as error:
                self.invalid.append(str(error))
            if value.get("schema") == "wordpress-hx.cli-event.v1":
                self.events.append(value)
            self.updates.put(None)

    def _read_stderr(self, stream) -> None:
        for line in stream:
            self.stderr_lines.append(line)
            self.updates.put(None)

    def assert_events_valid(self) -> None:
        assert not self.invalid, (
            "wphx dev --json printed events that fail the event contract:\n"
            + "\n".join(self.invalid)
        )

    def assert_complete_run(self, status: int) -> None:
        """After the process ended: its events are one complete run that ended with `status`."""
        self.assert_events_valid()
        try:
            CONTRACT.validate_cli_run(
                self.events, EVENT_VALIDATOR, exit_code=status, machine_roots=self.roots
            )
        except CONTRACT.ContractError as error:
            raise AssertionError(f"wphx dev --json: {error}") from None

    def wait_for(
        self,
        event: str,
        *,
        after: int = 0,
        predicate: Callable[[dict[str, object]], bool] | None = None,
        timeout: float = 20.0,
    ) -> tuple[int, dict[str, object]]:
        deadline = time.monotonic() + timeout
        while True:
            self.assert_events_valid()
            for index in range(after, len(self.events)):
                candidate = self.events[index]
                if candidate["event"] == event and (
                    predicate is None or predicate(candidate)
                ):
                    return index, candidate
            if self.process.poll() is not None:
                raise AssertionError(
                    f"development process exited {self.process.returncode} before {event}\n"
                    f"stdout:{''.join(self.stdout_lines)}\n"
                    f"stderr:{''.join(self.stderr_lines)}"
                )
            remaining = deadline - time.monotonic()
            if remaining <= 0:
                raise AssertionError(
                    f"timed out waiting for {event}\n"
                    f"stdout:{''.join(self.stdout_lines)}\n"
                    f"stderr:{''.join(self.stderr_lines)}"
                )
            try:
                self.updates.get(timeout=min(remaining, 0.25))
            except queue.Empty:
                pass

    def read_to_end(self) -> None:
        """After the process ended: wait until both readers reach the end of their pipes.

        The last events, such as command-completed, can still be in the pipe
        when the process has exited, and a loaded machine can take seconds to
        schedule the reader. The pipes close once wphx dev has exited, since
        nothing it starts shares them; the limit only reports a pipe that
        stays open."""
        for thread in (self.stdout_thread, self.stderr_thread):
            thread.join(timeout=60)
            assert not thread.is_alive(), (
                "an output pipe of wphx dev was still open 60 s after it exited: a process it started holds it"
            )

    def servers(self) -> list[int]:
        """The process groups of the compile server that this wphx dev runs; call it before signalling it."""
        return WARM.compile_server_groups(self.project, self.process.pid) if self.process.poll() is None else []

    def ended(self, sent: str, timeout: float, servers: list[int]) -> int:
        """The exit status once wphx dev has ended after `sent`, and no compile server of it (`servers`) is left.

        A wphx dev that does not end in time, and a compile server that it left, are killed before the test fails, so
        that a failing test leaves nothing running."""
        try:
            status = self.process.wait(timeout=timeout)
        except subprocess.TimeoutExpired:
            os.killpg(self.process.pid, signal.SIGKILL)
            self.process.wait()
            WARM.reap_compile_servers(servers, 0)
            raise AssertionError(
                f"wphx dev had not exited {timeout:.0f} s after {sent}; the test killed it and its compile server\n"
                f"stdout:{''.join(self.stdout_lines)}\n"
                f"stderr:{''.join(self.stderr_lines)}"
            ) from None
        left = WARM.reap_compile_servers(servers, 10)
        assert not left, f"wphx dev exited {status} after {sent} and left its compile server running (process groups {left})"
        return status

    def stop(self, *, timeout: float = 30.0) -> None:
        servers = self.servers()
        if self.process.poll() is None:
            self.process.send_signal(signal.SIGINT)
        status = self.ended("SIGINT", timeout, servers)
        self.read_to_end()
        assert status == 130, (
            f"development process exited {status}\n"
            f"stdout:{''.join(self.stdout_lines)}\n"
            f"stderr:{''.join(self.stderr_lines)}"
        )
        self.assert_complete_run(status)

    def hang_up(self, *, timeout: float = 30.0) -> None:
        """Close the terminal: a shell sends SIGHUP to the whole process group of each job."""
        servers = self.servers()
        os.killpg(self.process.pid, signal.SIGHUP)
        status = self.ended("SIGHUP", timeout, servers)
        self.read_to_end()
        assert status == 129, (
            f"development process exited {status} after SIGHUP\n"
            f"stdout:{''.join(self.stdout_lines)}\n"
            f"stderr:{''.join(self.stderr_lines)}"
        )
        self.assert_complete_run(status)


class WordPressAdmin:
    """An administrator logged in to a dev site the way a browser does it.

    wp-login.php sets its test cookie on GET and wants it back with the
    form POST; admin-ajax.php then gives the REST nonce of that session.
    """

    def __init__(self, origin: str, user: str, password: str) -> None:
        self.origin = origin.rstrip("/")
        self.cookies = http.cookiejar.CookieJar()
        self.opener = urllib.request.build_opener(
            urllib.request.HTTPCookieProcessor(self.cookies)
        )
        with self.opener.open(self.origin + "/wp-login.php", timeout=30) as response:
            response.read()
        form = urllib.parse.urlencode(
            {
                "log": user,
                "pwd": password,
                "wp-submit": "Log In",
                "redirect_to": self.origin + "/wp-admin/",
                "testcookie": "1",
            }
        ).encode()
        with self.opener.open(
            self.origin + "/wp-login.php", data=form, timeout=30
        ) as response:
            response.read()
        self.logged_in = any(
            cookie.name.startswith("wordpress_logged_in_") for cookie in self.cookies
        )
        self.nonce = ""
        if self.logged_in:
            with self.opener.open(
                self.origin + "/wp-admin/admin-ajax.php?action=rest-nonce", timeout=30
            ) as response:
                self.nonce = response.read().decode().strip()
            assert re.fullmatch(r"[0-9a-f]{10}", self.nonce), self.nonce

    def still_logged_in(self, origin: str) -> bool:
        """Whether this browser's cookies still open wp-admin at `origin`.

        WordPress names its login cookie after the site address, port included,
        so this holds only while the site keeps its port.
        """
        with self.opener.open(origin.rstrip("/") + "/wp-admin/profile.php", timeout=30) as response:
            response.read()
            return "wp-login.php" not in response.geturl()

    def rest(self, route: str, body: bytes, headers: dict[str, str]) -> dict[str, object]:
        assert self.logged_in
        request = urllib.request.Request(
            self.origin + "/?rest_route=" + route,
            data=body,
            headers={"X-WP-Nonce": self.nonce, **headers},
            method="POST",
        )
        with self.opener.open(request, timeout=30) as response:
            assert response.status == 201, response.status
            value = json.loads(response.read())
        assert isinstance(value, dict)
        return value


def http_get(url: str) -> tuple[int, bytes]:
    try:
        with urllib.request.urlopen(
            urllib.request.Request(url, headers={"Cache-Control": "no-cache"}), timeout=30
        ) as response:
            return response.status, response.read()
    except urllib.error.HTTPError as error:
        return error.code, error.read()


class ReloadProbe:
    def __init__(self, events_url: str, origin: str) -> None:
        self.events: queue.Queue[str] = queue.Queue()
        self.failure: queue.Queue[BaseException] = queue.Queue()
        self.connected = threading.Event()
        self.stopping = threading.Event()
        self.response = None
        self.thread = threading.Thread(
            target=self._run, args=(events_url, origin), daemon=True
        )
        self.thread.start()

    def _run(self, events_url: str, origin: str) -> None:
        try:
            request = urllib.request.Request(events_url, headers={"Origin": origin})
            with urllib.request.urlopen(request, timeout=300) as response:
                self.response = response
                assert response.status == 200
                assert response.headers["Content-Type"].startswith(
                    "text/event-stream"
                )
                self.connected.set()
                event_name = ""
                for raw_line in response:
                    line = raw_line.decode("utf-8").rstrip("\r\n")
                    if line.startswith("event: "):
                        event_name = line.removeprefix("event: ")
                    elif line == "" and event_name:
                        self.events.put(event_name)
                        event_name = ""
        except BaseException as error:
            if not self.stopping.is_set():
                self.failure.put(error)
                self.connected.set()

    def wait_connected(self, timeout: float = 10.0) -> None:
        assert self.connected.wait(timeout), "reload event stream did not connect"
        self.raise_failure()

    def assert_quiet(self, timeout: float) -> None:
        self.raise_failure()
        try:
            event = self.events.get(timeout=timeout)
        except queue.Empty:
            return
        raise AssertionError(f"unexpected reload event after failed build: {event}")

    def wait_reload(self, timeout: float = 20.0) -> None:
        self.raise_failure()
        try:
            event = self.events.get(timeout=timeout)
        except queue.Empty as error:
            self.raise_failure()
            raise AssertionError("timed out waiting for post-commit reload") from error
        assert event == "wordpresshx-reload"

    def raise_failure(self) -> None:
        try:
            error = self.failure.get_nowait()
        except queue.Empty:
            return
        raise AssertionError("reload event stream failed") from error

    def begin_stop(self) -> None:
        self.stopping.set()

    def stop(self) -> None:
        self.stopping.set()
        self.thread.join(timeout=5)
        assert not self.thread.is_alive(), "reload event stream survived server shutdown"


def expect_command_no_write(
    runtime: Runtime,
    project: Path,
    command: str,
    expected: int,
    code: str,
) -> None:
    before = snapshot(project)
    documents = runtime.command(project, command, expected=expected)
    diagnostic = next(value for value in documents if value.get("event") == "diagnostic")
    assert diagnostic["payload"]["diagnostic"]["code"] == code
    assert snapshot(project) == before
    runtime.no_write += 1


def check_plugin_readme(runtime: Runtime, project: Path) -> None:
    """Only the author's readme at an asset root belongs in the plugin and ZIP."""
    readme = project / "assets/readme.txt"
    unrelated = readme.with_name("notes.txt")
    plugin = project / "build/wordpress/typed-news"
    archive = project / "dist/typed-news.zip"
    assert not (plugin / "readme.txt").exists()
    data = "=== Typed News ===\r\n\r\nLe résumé du jour.\r\n".encode("utf-8")
    readme.write_bytes(data)
    unrelated.write_text("Private notes")
    runtime.command(project, "build")
    assert readme.read_bytes() == (plugin / "readme.txt").read_bytes() == data
    assert " * Update URI: false" in (plugin / "typed-news.php").read_text()
    assert not (plugin / "notes.txt").exists()
    with zipfile.ZipFile(archive) as package:
        assert package.read("typed-news/readme.txt") == data
        assert "typed-news/notes.txt" not in package.namelist()
    manifest = json.loads((project / "build/wordpress/_GeneratedFiles.json").read_text())
    entry = next(file for file in manifest["files"] if file["path"] == "build/wordpress/typed-news/readme.txt")
    assert entry["sourceSpans"][0]["path"] == "assets/readme.txt"
    assert entry["sourceSpans"][0]["sourceSha256"] == hashlib.sha256(data).hexdigest()
    assert "wphx.plugin-php-quality" not in entry["validatorIds"]

    config_path = project / "wordpress-hx.json"
    original_config = config_path.read_bytes()
    config = json.loads(original_config)
    config["paths"]["assetRoots"].append("extra")
    config_path.write_text(json.dumps(config))
    second = project / "extra/readme.txt"
    second.parent.mkdir()
    runtime.invoke(["lock", "--project", str(project)])
    # Refresh the IDE class path for the new asset root before measuring writes.
    runtime.command(project, "build")
    second.write_bytes(data)
    expect_command_no_write(runtime, project, "build", 5, "WPHX3301")
    config_path.write_bytes(original_config)
    second.unlink()
    second.parent.rmdir()
    runtime.invoke(["lock", "--project", str(project)])
    runtime.command(project, "build")

    for invalid in (b"\xff", b"", b"News\x00feed"):
        readme.write_bytes(invalid)
        expect_command_no_write(runtime, project, "build", 5, "WPHX3301")
    readme.unlink()
    unrelated.unlink()
    runtime.command(project, "build")
    assert not (plugin / "readme.txt").exists()
    with zipfile.ZipFile(archive) as package:
        assert "typed-news/readme.txt" not in package.namelist()


def php_quality_policy_sha256(runtime: Runtime) -> str:
    tool_root = (runtime.entry.parent / "php-quality").resolve(strict=True)
    framed = bytearray()
    for relative in PHP_QUALITY_POLICY_FILES:
        content_sha256 = hashlib.sha256((tool_root / relative).read_bytes()).hexdigest()
        framed.extend(relative.encode())
        framed.append(0)
        framed.extend(content_sha256.encode())
        framed.append(0)
    return hashlib.sha256(framed).hexdigest()


def php_quality_composer_lock_sha256(runtime: Runtime) -> str:
    lock = (runtime.entry.parent / "php-quality" / "composer.lock").resolve(
        strict=True
    )
    return hashlib.sha256(lock.read_bytes()).hexdigest()


def assert_php_quality_event(documents: list[dict[str, object]]) -> tuple[str, str]:
    """The passing gate's stage-completed event; returns its policy and report digests."""
    completed = [
        value
        for value in documents
        if value.get("event") == "stage-completed"
        and value.get("stage") == "format-and-static-check"
    ]
    assert len(completed) == 1
    event = completed[0]
    assert event["status"] == "passed"
    payload = event["payload"]
    assert isinstance(payload, dict)
    assert payload["reason"] == (
        "pinned lint, formatter, WPCS, compatibility, PHPStan, symbol, and "
        "autoload gates passed"
    )
    for name in ("policyDigest", "reportDigest"):
        assert re.fullmatch(r"[0-9a-f]{64}", payload[name])
    return str(payload["policyDigest"]), str(payload["reportDigest"])


def assert_php_quality_report(
    runtime: Runtime,
    project: Path,
    plugin: Path,
    *,
    public_php_files: int,
    private_php_files: int,
    classmap_entries: int,
) -> dict[str, object]:
    report_path = project / "build/wordpress/.wphx/php-quality.json"
    report_bytes = report_path.read_bytes()
    report = json.loads(report_bytes)
    assert canonical(report) == report_bytes
    assert report["schema"] == "wordpress-hx.php-quality-report.v1"
    assert report["status"] == "passed"
    assert report["tools"] == list(PHP_QUALITY_TOOLS)

    expected_policy_sha256 = php_quality_policy_sha256(runtime)
    expected_lock_sha256 = php_quality_composer_lock_sha256(runtime)
    assert report["policy"] == {
        "composerLockSha256": expected_lock_sha256,
        "id": "wp70-release-generated-php-v1",
        "sha256": expected_policy_sha256,
        "wordpressStubsSha256": WORDPRESS_STUBS_SHA256,
    }
    expected_private_level = 0 if private_php_files else -1
    expected_autoload = (
        "authoritative-private-classmap"
        if private_php_files
        else "native-require-closure"
    )
    assert report["checks"] == {
        "autoload": expected_autoload,
        "classmapEntries": classmap_entries,
        "duplicateSymbols": "none",
        "formatChangedFiles": 0,
        "phpFileCount": public_php_files + private_php_files,
        "phpStanPrivateLevel": expected_private_level,
        "phpStanPublicLevel": 6,
        "privatePhpFileCount": private_php_files,
        "publicPhpFileCount": public_php_files,
        "syntaxFloor": "7.4.33",
        "wordpressCodingStandards": "passed",
    }

    plugin_files = sorted(path for path in plugin.rglob("*") if path.is_file())
    report_files = report["files"]
    assert isinstance(report_files, list)
    report_by_path = {value["path"]: value for value in report_files}
    assert len(report_by_path) == len(report_files)
    assert set(report_by_path) == {
        path.relative_to(plugin).as_posix() for path in plugin_files
    }
    for path in plugin_files:
        value = report_by_path[path.relative_to(plugin).as_posix()]
        assert set(value) == {"lane", "path", "role", "sha256", "sizeBytes"}
        assert value["sha256"] == hashlib.sha256(path.read_bytes()).hexdigest()
        assert value["sizeBytes"] == path.stat().st_size

    manifest_path = project / "build/wordpress/_GeneratedFiles.json"
    manifest = json.loads(manifest_path.read_text())
    validators = {
        value["validatorId"]: value for value in manifest["validators"]
    }
    quality_validator = validators["wphx.plugin-php-quality"]
    assert quality_validator == {
        "configSha256": expected_lock_sha256,
        "outcome": "passed",
        "scope": "complete-staged-tree",
        "tool": "WordPressHx pinned generated-PHP quality gate",
        "toolSha256": expected_policy_sha256,
        "validatorId": "wphx.plugin-php-quality",
        "version": "sdk-026-v1",
    }
    manifest_files = {value["path"]: value for value in manifest["files"]}
    quality_relative = "build/wordpress/.wphx/php-quality.json"
    quality_artifact = manifest_files[quality_relative]
    assert quality_artifact["kind"] == "build.php-quality-report.json"
    assert quality_artifact["contentSha256"] == hashlib.sha256(report_bytes).hexdigest()
    assert quality_artifact["sizeBytes"] == len(report_bytes)
    assert quality_artifact["validatorIds"] == ["wphx.plugin-php-quality"]
    plugin_prefix = f"build/wordpress/{plugin.name}/"
    plugin_artifacts = [
        value for path, value in manifest_files.items() if path.startswith(plugin_prefix)
    ]
    assert len(plugin_artifacts) == len(plugin_files)
    assert all(
        "wphx.plugin-php-quality" in value["validatorIds"]
        for value in plugin_artifacts
    )
    return report


def reject_tampered_php_quality_policy(runtime: Runtime, project: Path) -> None:
    runtime_bundle = runtime.entry.parent / "php-quality"
    assert runtime_bundle.is_symlink()
    original_target = os.readlink(runtime_bundle)
    original_root = runtime_bundle.resolve(strict=True)
    temporary_parent = Path(os.environ.get("TMPDIR", "/tmp")).resolve()
    with tempfile.TemporaryDirectory(
        prefix="wordpresshx-quality-policy-tamper-", dir=temporary_parent
    ) as raw:
        tampered_root = Path(raw) / "php-quality"
        tampered_root.mkdir()
        for relative in PHP_QUALITY_POLICY_FILES:
            shutil.copy2(original_root / relative, tampered_root / relative)
        os.symlink(
            original_root / "vendor",
            tampered_root / "vendor",
            target_is_directory=True,
        )
        policy_path = tampered_root / "phpstan-public.neon"
        policy_path.write_text(policy_path.read_text() + "# rejected test mutation\n")
        runtime_bundle.unlink()
        os.symlink(tampered_root, runtime_bundle, target_is_directory=True)
        try:
            expect_command_no_write(runtime, project, "build", 6, "WPHX3400")
        finally:
            runtime_bundle.unlink(missing_ok=True)
            os.symlink(original_target, runtime_bundle, target_is_directory=True)
    assert runtime_bundle.resolve(strict=True) == original_root


def reject_invalid_private_classmap(plugin: Path) -> None:
    before = snapshot(plugin)
    temporary_parent = Path(os.environ.get("TMPDIR", "/tmp")).resolve()
    with tempfile.TemporaryDirectory(
        prefix="wordpresshx-quality-classmap-", dir=temporary_parent
    ) as raw:
        stage = Path(raw) / plugin.name
        shutil.copytree(plugin, stage)
        classmap_path = stage / "private/wordpresshx/classmap.php"
        source = classmap_path.read_text()
        changed, replacements = re.subn(
            r"(\n\t')([^']+)('\s+=>)",
            lambda match: match.group(1)
            + match.group(2)
            + "\\\\Rejected"
            + match.group(3),
            source,
            count=1,
        )
        assert replacements == 1 and changed != source
        classmap_path.write_text(changed)
        result = subprocess.run(
            ["php", str(ROOT / "tooling/php-quality/run.php"), str(stage)],
            text=True,
            capture_output=True,
            check=False,
        )
        assert result.returncode == 6
        assert result.stdout == ""
        assert "private PHP classmap key does not match its declaration" in result.stderr
        assert str(stage) not in result.stderr
        assert str(ROOT) not in result.stderr
    assert snapshot(plugin) == before


def php_matrix(plugin: Path, bootstrap_class: str) -> None:
    for image in PHP_IMAGES:
        for path in sorted(plugin.rglob("*.php")):
            relative = path.relative_to(plugin.parent.parent.parent).as_posix()
            subprocess.run(
                [
                    "docker",
                    "run",
                    "--rm",
                    "--network",
                    "none",
                    "--mount",
                    f"type=bind,src={plugin.parent.parent.parent},dst=/project,readonly",
                    image,
                    "php",
                    "-l",
                    f"/project/{relative}",
                ],
                check=True,
                text=True,
                capture_output=True,
            )
    result = subprocess.run(
        ["php", str(ROOT / "scripts/scaffold/plugin-native-caller.php"), str(plugin / f"{plugin.name}.php"), bootstrap_class],
        check=True,
        text=True,
        capture_output=True,
    )
    assert json.loads(result.stdout) == {
        "booted": True,
        "class": bootstrap_class,
        "methods": ["boot", "isBooted"],
        "outputBytes": 0,
    }


def private_site_source(source: str, marker: str) -> str:
    """One action and two filters; the priority-5 filter runs before the default-priority one."""
    result = source.replace(
        "WordPress.plugin();",
        "WordPress.plugin({\n"
        "\t\thooks: [\n"
        "\t\t\tHook.action(Hooks.init, countInit),\n"
        "\t\t\tHook.filter(Hooks.theTitle, filterTitle),\n"
        "\t\t\tHook.filter(Hooks.theTitle, bracketTitle, Priority.of(5))\n"
        "\t\t]\n"
        "\t});\n\n"
        "\tstatic var initCalls = 0;\n\n"
        "\tpublic static function countInit():Void {\n"
        "\t\tinitCalls++;\n"
        "\t}\n\n"
        "\tpublic static function bracketTitle(title:String):String {\n"
        '\t\treturn "[" + title + "]";\n'
        "\t}\n\n"
        "\tpublic static function filterTitle(title:String, postId:Int):String {\n"
        f'\t\treturn postId > 0 ? title + ":{marker}" + initCalls : title;\n'
        "\t}",
    )
    assert result != source
    return result


def ordered_site_source(source: str, marker: str, first: str, second: str) -> str:
    """private_site_source plus two callbacks on one filter at one priority, registered first, then second.

    The plugin declares its own filter typed_<marker>_order. markRed and
    markBlue each append their color to the value, so apply_filters shows the
    order in which WordPress ran them. The class defines markBlue before
    markRed, so the hooks list names them in an order that is neither the
    order of the methods nor the alphabet's.
    """
    hooked = private_site_source(source, marker)
    result = hooked.replace(
        "\t\t\tHook.filter(Hooks.theTitle, bracketTitle, Priority.of(5))\n",
        "\t\t\tHook.filter(Hooks.theTitle, bracketTitle, Priority.of(5)),\n"
        f"\t\t\tHook.filter(orderTrail, {first}),\n"
        f"\t\t\tHook.filter(orderTrail, {second})\n",
    ).replace(
        "\tstatic var initCalls = 0;\n",
        "\t/** Fired only by the lane's probe: apply_filters( 'typed_"
        + marker
        + "_order', '' ). */\n"
        "\tpublic static final orderTrail:FilterHook<(trail:String) -> String> = Hook.declareFilter(\"typed_"
        + marker
        + "_order\");\n\n"
        "\tpublic static function markBlue(trail:String):String {\n"
        '\t\treturn trail + "blue;";\n'
        "\t}\n\n"
        "\tpublic static function markRed(trail:String):String {\n"
        '\t\treturn trail + "red;";\n'
        "\t}\n\n"
        "\tstatic var initCalls = 0;\n",
    )
    assert result.count("orderTrail") == 3 and {first, second} == {"markRed", "markBlue"}, result
    return result


# The order of the two same-priority callbacks in the hooks list of
# ordered_site_source, as first written and after the swap.
DECLARED_ORDER = ("markRed", "markBlue")
SWAPPED_ORDER = ("markBlue", "markRed")


def expected_order_registrations(namespace: str, marker: str, order: tuple[str, str]) -> str:
    """Hand-written: one add_filter per callback, at the default priority 10 with one argument, in hooks list order."""
    bridge = f"\\{namespace}\\PrivateBridge::class"
    return "".join(f"\\add_filter( 'typed_{marker}_order', array( {bridge}, '{method}' ), 10, 1 );\n" for method in order)


def expected_registrations(namespace: str) -> str:
    """Hand-written native registrations: add_action/add_filter(hook, callable, priority, accepted_args)."""
    bridge = f"\\{namespace}\\PrivateBridge::class"
    return (
        "<?php\n\n"
        "declare(strict_types=1);\n\n"
        "if ( ! defined( 'ABSPATH' ) ) {\n\treturn;\n}\n"
        f"\\add_action( 'init', array( {bridge}, 'countInit' ), 10, 0 );\n"
        f"\\add_filter( 'the_title', array( {bridge}, 'filterTitle' ), 10, 2 );\n"
        f"\\add_filter( 'the_title', array( {bridge}, 'bracketTitle' ), 5, 1 );\n"
    )


def names_of(namespace: str) -> tuple[str, str]:
    """The name and the slug of the plugin with this PHP namespace, which has a `_` after a word that PHP reserves."""
    words = [word.removesuffix("_") for word in namespace.split("\\")]
    return " ".join(words), "-".join(word.lower() for word in words)


def expected_adapter_lines(namespace: str) -> list[str]:
    """Hand-written adapter lines: loose parameters, an exact type check (an Int may be its decimal string), then the typed call or a pass-through."""
    name, slug = names_of(namespace)
    escaped = namespace.replace("\\", "\\\\")
    title_args = "(string $title, int $postId)"
    return [
        "\tpublic static function countInit(): void {",
        "\tpublic static function filterTitle($title = null, $postId = null) {",
        "\t\tif ( \\is_string( $title ) && ( \\is_int( $postId ) || ( \\is_string( $postId ) && (string) (int) $postId === $postId ) ) "
        "&& (int) $postId >= -2147483648 && (int) $postId <= 2147483647 ) {",
        f"\t\t\t\\_doing_it_wrong( '{escaped}\\\\PrivateBridge::filterTitle', '{name} ({slug}): the_title passed arguments "
        f"that do not match {title_args}; filterTitle was skipped and the first argument was returned unchanged.', '0.0.0' );",
        "\t\treturn $title;",
        "\tpublic static function bracketTitle($title = null) {",
        "\t\tif ( \\is_string( $title ) ) {",
        f"\t\t\t\\_doing_it_wrong( '{escaped}\\\\PrivateBridge::bracketTitle', '{name} ({slug}): the_title passed arguments "
        "that do not match (string $title); bracketTitle was skipped and the first argument was returned unchanged.', '0.0.0' );",
    ]


def expected_loose_calls() -> dict[str, object]:
    """Hand-derived from WordPress 7.0 behavior for callers that pass fewer arguments or null.

    Priority 5 runs bracketTitle (one string argument), then priority 10 runs
    core wptexturize, convert_chars and trim, then filterTitle (string, int).
    An adapter whose arguments do not match returns its first argument unchanged
    and reports through _doing_it_wrong. For a null title, core trim() turns
    null into '' before filterTitle runs, so filterTitle applies.
    """

    def wrong(namespace: str, method: str, arguments: str) -> dict[str, str]:
        name, slug = names_of(namespace)
        return {
            "function": namespace + "\\PrivateBridge::" + method,
            "message": f"{name} ({slug}): the_title passed arguments "
            f"that do not match {arguments}; {method} was skipped and the first argument was returned unchanged.",
            "version": "0.0.0",
        }

    title_args = "(string $title, int $postId)"
    skipped_filter = [
        wrong("Typed\\News", "filterTitle", title_args),
        wrong("Typed\\Print_", "filterTitle", title_args),
    ]
    return {
        "oneArgument": {"title": "[[seed]]", "doingItWrong": skipped_filter},
        "nullPostId": {"title": "[[seed]]", "doingItWrong": skipped_filter},
        "nullTitle": {
            "title": ":news1:pages1",
            "doingItWrong": [
                wrong("Typed\\News", "bracketTitle", "(string $title)"),
                wrong("Typed\\Print_", "bracketTitle", "(string $title)"),
            ],
        },
    }


TAMPER_MACRO = """package typed.news;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr.Field;
import sys.io.File;
#end

/** Test-only project macro that rewrites the SDK plugin plan after the SDK wrote it. */
final class Tamper {
\t#if macro
\tpublic static function install(from:String, to:String):Array<Field> {
\t\tContext.onGenerate(_ -> {
\t\t\tfinal path = Context.definedValue("wordpress-hx-plan-output");
\t\t\tfinal plan = File.getContent(path);
\t\t\tif (plan.indexOf(from) < 0) {
\t\t\t\tContext.error("tamper target is missing from the plan", Context.currentPos());
\t\t\t}
\t\t\tFile.saveContent(path, StringTools.replace(plan, from, to));
\t\t});
\t\treturn Context.getBuildFields();
\t}
\t#end
}
"""

# A dynamic block that only a rewritten plan holds; @FIELDS@ is its attribute fields.
GHOST_BLOCKS = (
    '"blocks":[{"attributes":"typed.news.Ghost","context":null,"endColumn":3,"endLine":1,"fields":[@FIELDS@],"name":"typed-news/ghost",'
    '"render":{"attributesName":"ghost","className":"typed.news.markup.Ghost","contentName":null,"contextName":null,"endColumn":3,'
    '"endLine":1,"loader":null,"methodName":"render","settings":[],"sourcePath":"src/typed/news/Site.hx","startColumn":1,"startLine":1},'
    '"sourcePath":"src/typed/news/Site.hx","startColumn":1,"startLine":1,"style":null,"viewScript":null}]'
)

# (text in the SDK-written plan, replacement, expected WPHX3301 message). The
# plan reader must reject each one, even though Haxe typing succeeded.
PLAN_TAMPERING = (
    # A star and a slash would end the PHP comment that holds the plugin header.
    (
        '"updateUri":"false"',
        '"updateUri":"https://updates.example.com/*/"',
        "plugin updateUri is neither false nor an https URI with a host",
    ),
    ('"hook":"init"', '"hook":"save_post"', "plugin hook save_post has neither a reviewed WordPress contract nor a declared one"),
    (
        '"hook":"the_title","kind":"filter","postType":null,"priority":5',
        '"hook":"init","kind":"filter","postType":null,"priority":5',
        "plugin hook init is a WordPress action, not a filter",
    ),
    (
        '"returnType":"String"',
        '"returnType":"Int"',
        "plugin hook callback typed.news.Site.filterTitle return type does not match the_title",
    ),
    (
        '"hooks":[',
        '"hooks":[{"callback":{"className":"typed.news.Site","endColumn":3,"endLine":2,"methodName":"bracketTitle",'
        '"parameters":[{"name":"title","type":"String"}],"returnType":"String","settings":[],"sourcePath":"src/typed/news/Site.hx",'
        '"startColumn":1,"startLine":1},"hook":"wp_insert_post_data","kind":"filter","postType":null,"priority":10},',
        "plugin hook wp_insert_post_data has neither a reviewed WordPress contract nor a declared one",
    ),
    (
        '{"name":"postId","type":"Int"}',
        '{"name":"postId","type":"String"}',
        "plugin hook callback typed.news.Site.filterTitle parameter postId does not match the_title",
    ),
    (
        '{"name":"postId","type":"Int"}]',
        '{"name":"postId","type":"Int"},{"name":"extra","type":"Int"}]',
        "plugin hook callback typed.news.Site.filterTitle does not accept a valid argument prefix of the_title",
    ),
    (
        '"methodName":"bracketTitle"',
        '"methodName":"registerBlocks"',
        "plugin hook callback is not a closed Haxe static method identity",
    ),
    (
        '[{"name":"title","type":"String"}]',
        '[{"name":"_GET","type":"String"}]',
        "plugin hook callback parameter name is not a Haxe identifier PHP accepts",
    ),
    # Haxe rejects `this` as a parameter name, so only a rewritten plan can hold
    # it; PHP refuses to load a method with a $this parameter.
    (
        '[{"name":"title","type":"String"}]',
        '[{"name":"this","type":"String"}]',
        "plugin hook callback parameter name is not a Haxe identifier PHP accepts",
    ),
    # A source position beyond the Haxe Int range: Node would read it as 1e+21.
    (
        '"endColumn":3,',
        '"endColumn":999999999999999999999,',
        "plugin compiler plan endColumn is outside the supported range",
    ),
    # A dynamic block whose attributes record has no fields: the render adapter
    # would pass the render function an empty record.
    (
        '"blocks":[]',
        GHOST_BLOCKS.replace("@FIELDS@", ""),
        "plugin block typed-news/ghost is dynamic but records no attribute fields",
    ),
    # The render adapter stores each attribute in a PHP variable of its name.
    # Haxe cannot name a field `this`, and the macro refuses the other two at the
    # field, so only a rewritten plan can hold them: PHP refuses to load a method
    # that assigns $this or $GLOBALS, and $block_attributes is the adapter's
    # parameter, which would make every later attribute its default.
    (
        '"blocks":[]',
        GHOST_BLOCKS.replace("@FIELDS@", '{"name":"this","type":"String"}'),
        "plugin block typed-news/ghost attribute field name is not a unique Haxe identifier PHP accepts",
    ),
    (
        '"blocks":[]',
        GHOST_BLOCKS.replace("@FIELDS@", '{"name":"GLOBALS","type":"String"}'),
        "plugin block typed-news/ghost attribute field name is not a unique Haxe identifier PHP accepts",
    ),
    (
        '"blocks":[]',
        GHOST_BLOCKS.replace("@FIELDS@", '{"name":"block_attributes","type":"String"}'),
        "plugin block typed-news/ghost attribute field block_attributes is a variable of the generated PHP render adapter",
    ),
    # A sidebar whose name WordPress's editor plugin registry refuses.
    (
        '"editor":[]',
        '"editor":[{"endColumn":3,"endLine":1,"kind":"sidebar","name":"Typed News","sourcePath":"src/typed/news/Site.hx",'
        '"startColumn":1,"startLine":1}]',
        "plugin editor entry sidebar Typed News is invalid or listed twice",
    ),
)


def reject_tampered_plans(runtime: Runtime, project: Path, source: str) -> None:
    """A project macro can rewrite the plan; the CLI must refuse to emit PHP from a tampered one."""
    source_path = project / "src/typed/news/Site.hx"
    tamper_path = project / "src/typed/news/Tamper.hx"
    good_source = source_path.read_text()
    good_outputs = output_snapshot(project)
    tamper_path.write_text(TAMPER_MACRO)
    hooked = private_site_source(source, "news")
    try:
        for original, replacement, message in PLAN_TAMPERING:
            tampered = hooked.replace(
                "final class Site {",
                f"@:build(typed.news.Tamper.install('{original}', '{replacement}'))\nfinal class Site {{",
            )
            assert tampered != hooked
            source_path.write_text(tampered)
            documents = runtime.command(project, "build", expected=5)
            diagnostic = next(value for value in documents if value.get("event") == "diagnostic")
            assert diagnostic["payload"]["diagnostic"]["code"] == "WPHX3301", diagnostic
            assert diagnostic["payload"]["diagnostic"]["message"] == message, diagnostic
            assert output_snapshot(project) == good_outputs
            runtime.no_write += 1
    finally:
        tamper_path.unlink()
        source_path.write_text(good_source)


def expected_private_prefix(slug: str) -> tuple[str, str]:
    identity = b"wordpress-hx.private-runtime.v1\0" + slug.encode() + b"\0plugin"
    digest = hashlib.sha256(identity).hexdigest()
    return "wphx_internal.p" + digest[:24], digest


def private_php_matrix(
    first_plugin: Path,
    second_plugin: Path,
    first_bridge: str,
    second_bridge: str,
    first_private: str,
    second_private: str,
    expected_title: str,
) -> list[dict[str, object]]:
    results: list[dict[str, object]] = []
    for image in PHP_IMAGES:
        subprocess.run(
            [
                "docker",
                "run",
                "--rm",
                "--network",
                "none",
                "--mount",
                f"type=bind,src={first_plugin},dst=/first,readonly",
                "--mount",
                f"type=bind,src={second_plugin},dst=/second,readonly",
                image,
                "sh",
                "-euc",
                "find /first /second -type f -name '*.php' -print0 | sort -z | xargs -0 -n 1 php -l >/dev/null",
            ],
            check=True,
            text=True,
            capture_output=True,
        )
        probe = subprocess.run(
            [
                "docker",
                "run",
                "--rm",
                "--network",
                "none",
                "--mount",
                f"type=bind,src={ROOT},dst=/repo,readonly",
                "--mount",
                f"type=bind,src={first_plugin},dst=/first,readonly",
                "--mount",
                f"type=bind,src={second_plugin},dst=/second,readonly",
                image,
                "php",
                "/repo/scripts/scaffold/plugin-private-caller.php",
                f"/first/{first_plugin.name}.php",
                f"/second/{second_plugin.name}.php",
                first_bridge,
                second_bridge,
                first_private,
                second_private,
                expected_title,
            ],
            check=True,
            text=True,
            capture_output=True,
        )
        payload = json.loads(probe.stdout)
        # The adapter accepts its arguments loosely and checks them itself.
        signature = {"parameters": [None, None], "return": None}
        # Each plugin: init; the_title twice; typed_<marker>_order twice.
        assert payload == {
            "actionCount": 2,
            "expectedMatched": True,
            "filterCount": 8,
            "filteredTitle": expected_title,
            "firstPrivateLoaded": True,
            "firstSignature": signature,
            "leftVariables": [],
            "outputBytes": 0,
            "prefixesDistinct": True,
            "secondPrivateLoaded": True,
            "secondSignature": signature,
        }
        samples = subprocess.run(
            [
                "docker",
                "run",
                "--rm",
                "--network",
                "none",
                "--mount",
                f"type=bind,src={ROOT},dst=/repo,readonly",
                "--mount",
                f"type=bind,src={first_plugin},dst=/first,readonly",
                image,
                "sh",
                "-euc",
                'for sample in $(seq 1 25); do php -d opcache.enable_cli=0 /repo/scripts/scaffold/plugin-private-cold-boot.php "$1" "$2" "$3"; done',
                "private-cold-boot",
                f"/first/{first_plugin.name}.php",
                first_bridge,
                "seed:news0",
            ],
            check=True,
            text=True,
            capture_output=True,
        )
        observations = [json.loads(line) for line in samples.stdout.splitlines()]
        assert len(observations) == 25
        assert all(
            value["expectedMatched"] is True
            and value["actionCount"] == 1
            and value["filterCount"] == 4
            and value["result"] == "seed:news0"
            and isinstance(value["elapsedNanoseconds"], int)
            and value["elapsedNanoseconds"] > 0
            for value in observations
        )
        median = int(statistics.median(value["elapsedNanoseconds"] for value in observations))
        assert median < 20_000_000
        results.append(
            {
                "image": image,
                "coldBootP50Nanoseconds": median,
                "sampleCount": 25,
                "coexistence": "passed",
            }
        )
    return results


def build_init_only(runtime: Runtime, parent: Path) -> None:
    """A plugin whose only hook callback takes no hook argument passes the PHP quality gate.

    Such an adapter never reports a mismatch, so the adapter class declares no
    reporting flag: PHPStan level 6 refuses a static property that is written
    but never read.
    """
    runtime.scaffold(["new", "plugin", "typed-init", "--project", str(parent)])
    project = parent / "typed-init"
    site = project / "src/typed/init/Site.hx"
    source = site.read_text()
    hooked = source.replace(
        "WordPress.plugin();",
        "WordPress.plugin({hooks: [Hook.action(Hooks.init, countInit)]});\n\n"
        "\tpublic static function countInit():Void {}",
    )
    assert hooked != source
    site.write_text(hooked)
    runtime.command(project, "build")
    bridge = (project / "build/wordpress/typed-init/includes/PrivateBridge.php").read_text()
    assert "\tpublic static function countInit(): void {" in bridge, bridge
    assert "$reporting" not in bridge, bridge


# Classes whose PHP file is not where their Haxe file is, each with a doc comment of its own. By hand, from the PHP that Haxe 4.3.7
# writes: a function outside a class and a private class go into a folder named after the module, a package with the name of a PHP
# keyword gets `_hx`, and a second class of a module gets its own file, here one of a module without a package.
DOC_COMMENT_SOURCES = {
    "typed/docs/Helpers.hx": """package typed.docs;

/** Kept: function of a module. */
function shout(text:String):String {
\treturn new Secret(text).text + "!";
}

/** Kept: private class. Copyright 2026 the author. */
private class Secret {
\tpublic final text:String;

\tpublic function new(text:String) {
\t\tthis.text = text;
\t}
}
""",
    "typed/docs/list/Shelf.hx": """package typed.docs.list;

/** Kept: package with a PHP keyword. */
final class Shelf {
\tpublic static function name(text:String):String {
\t\treturn text + "?";
\t}
}
""",
    "Root.hx": """/** Kept: class without a package. */
final class Root {
\tpublic static function name(text:String):String {
\t\treturn RootSecond.name(text);
\t}
}

/** Kept: second class of a module. */
final class RootSecond {
\tpublic static function name(text:String):String {
\t\treturn text + ".";
\t}
}
""",
}
DOC_COMMENT_FILES = {
    "typed/docs/_Helpers/Helpers_Fields_.php": "Kept: function of a module.",
    "typed/docs/_Helpers/Secret.php": "Kept: private class. Copyright 2026 the author.",
    "typed/docs/list_hx/Shelf.php": "Kept: package with a PHP keyword.",
    "Root.php": "Kept: class without a package.",
    "RootSecond.php": "Kept: second class of a module.",
}


def build_doc_comments(runtime: Runtime, parent: Path) -> None:
    """The private PHP has the doc comments of every class of the project, and none of Haxe's library or wordpresshx.api."""
    runtime.scaffold(["new", "plugin", "typed-docs", "--project", str(parent)])
    project = parent / "typed-docs"
    site = project / "src/typed/docs/Site.hx"
    source = site.read_text()
    hooked = source.replace(
        "WordPress.plugin();",
        "WordPress.plugin({hooks: [Hook.filter(Hooks.theTitle, label)]});\n\n"
        "\tpublic static function label(title:String):String {\n"
        "\t\tfinal post = wordpresshx.api.Posts.find(Post, 1);\n"
        "\t\treturn post == null ? Root.name(typed.docs.list.Shelf.name(typed.docs.Helpers.shout(title))) : post.title;\n\t}",
    )
    assert hooked != source
    site.write_text(hooked)
    for name, text in DOC_COMMENT_SOURCES.items():
        path = project / "src" / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text)
    runtime.command(project, "build")
    (root,) = (project / "build/wordpress/typed-docs/private/wordpresshx/runtime/wphx_internal").iterdir()
    for name, comment in DOC_COMMENT_FILES.items():
        assert comment in (root / name).read_text(), f"{name} lost its comment: {comment}"
    for name in ("Array_hx.php", "php/Boot.php", "wordpresshx/api/_internal/TypedReads.php"):
        assert "/**" not in (root / name).read_text().split("\nnamespace ")[1], f"{name} has a doc comment of a library"


def build_large_plugin(runtime: Runtime, parent: Path) -> None:
    """An author's plugin builds when its PHP is larger than the 160 KiB (private) and 400 KiB (all files) that our own test plugins stay below."""
    runtime.scaffold(["new", "plugin", "typed-large", "--project", str(parent)])
    project = parent / "typed-large"
    site = project / "src/typed/large/Site.hx"
    source = site.read_text()
    text = "0123456789abcdef" * 25_600
    hooked = source.replace(
        "WordPress.plugin();",
        "WordPress.plugin({hooks: [Hook.filter(Hooks.theTitle, label)]});\n\n"
        f'\tstatic final TEXT = "{text}";\n\n'
        "\tpublic static function label(title:String):String {\n"
        "\t\treturn title + TEXT.length;\n\t}",
    )
    assert hooked != source
    site.write_text(hooked)
    runtime.command(project, "build")
    private = project / "build/wordpress/typed-large/private/wordpresshx"
    (site_php,) = private.glob("runtime/wphx_internal/*/typed/large/Site.php")
    assert text in site_php.read_text()
    assert sum(path.stat().st_size for path in private.rglob("*.php")) > 409_600


# A markup filter for the plugin echo-press, whose slug starts with a PHP keyword.
RESERVED_SLUG_BADGE = """package echo.press.markup;

final class TitleBadge {
\tpublic static function decorate(title:String, postId:Int):ServerMarkup {
\t\treturn <span class="echo-title">{title} #{postId}</span>;
\t}
}
"""

# Loads the plugin's PHP with stand-ins for what it uses of WordPress, a constant and two functions, then runs its the_title filter.
RESERVED_SLUG_CALLER = (
    'define("ABSPATH", "/"); function add_filter(string $hook, callable $callback): void { $GLOBALS["filters"][$hook] = $callback; }'
    " function esc_html(string $text): string { return htmlspecialchars($text, ENT_QUOTES); }"
    ' require "/plugin/includes/autoload.php";'
    ' echo ($GLOBALS["filters"]["the_title"])("<b>", 7);'
)


def build_reserved_slug(runtime: Runtime, parent: Path) -> None:
    """A plugin whose slug has a word that PHP reserves builds, with a markup package (wordpresshx-not).

    PHP 7.4 does not accept the keyword `Echo` in a namespace name, so the
    plugin echo-press gets the namespace `Echo_\\Press`, and its markup classes
    `Echo_\\Press\\Markup`. Without the `_`, reflaxe.php's check of the markup
    namespace stops the build, and so does the build's PHP 7.4 compatibility
    check of the plugin's own namespace. PHP 7.4 and 8.4 then load the
    plugin's PHP and run its markup filter.
    """
    runtime.scaffold(["new", "plugin", "echo-press", "--project", str(parent)])
    project = parent / "echo-press"
    (project / "src/echo/press/markup/TitleBadge.hx").write_text(RESERVED_SLUG_BADGE)
    site = project / "src/echo/press/Site.hx"
    source = site.read_text()
    hooked = source.replace(
        "import wordpresshx.WordPress;",
        "import echo.press.markup.TitleBadge;\nimport wordpresshx.WordPress;",
    ).replace("WordPress.plugin();", "WordPress.plugin({hooks: [Hook.filter(Hooks.theTitle, TitleBadge.decorate)]});")
    assert hooked.count("TitleBadge") == 2, hooked
    site.write_text(hooked)
    runtime.command(project, "build")
    plugin = project / "build/wordpress/echo-press"
    assert "\nnamespace Echo_\\Press;\n" in (plugin / "includes/PrivateBridge.php").read_text()
    badges = sorted((plugin / "includes/markup/modules").rglob("*TitleBadge.php"))
    assert len(badges) == 1 and "\nnamespace Echo_\\Press\\Markup;\n" in badges[0].read_text(), badges
    for image in PHP_IMAGES:
        result = subprocess.run(
            [
                "docker",
                "run",
                "--rm",
                "--network",
                "none",
                "--mount",
                f"type=bind,src={plugin},dst=/plugin,readonly",
                image,
                "php",
                "-r",
                RESERVED_SLUG_CALLER,
            ],
            check=False,
            text=True,
            capture_output=True,
        )
        assert result.returncode == 0 and result.stdout == '<span class="echo-title">&lt;b&gt; #7</span>', (
            image,
            result.returncode,
            result.stdout,
            result.stderr,
        )


# Parses every PHP file of the theme; prints the refused file and PHP's message.
RESERVED_THEME_LINT = 'for f in $(find /theme -name "*.php"); do php -l "$f" >/dev/null 2>&1 || { php -l "$f"; exit 1; }; done'


def build_reserved_theme_slug(runtime: Runtime, parent: Path) -> None:
    """A theme whose slug has a word that PHP reserves builds (wordpresshx-not).

    `wphx new theme list-press` writes templates in server HXX, so the build
    compiles a markup package. `List` is a PHP keyword, so the theme's
    namespace is `List_\\Press_Theme` and its markup classes
    `List_\\Press_Theme\\Markup`;
    without the `_`, reflaxe.php's check of the markup namespace stops the
    build. PHP 7.4 and 8.4 then parse every PHP file of the theme.
    """
    runtime.scaffold(["new", "theme", "list-press", "--project", str(parent)])
    project = parent / "list-press"
    runtime.command(project, "build")
    theme = project / "build/wordpress/list-press"
    namespaces = sorted(
        {line for path in theme.rglob("*.php") for line in path.read_text().splitlines() if line.startswith("namespace ")}
    )
    assert namespaces == ["namespace List_\\Press_Theme;", "namespace List_\\Press_Theme\\Markup;"], namespaces
    for image in PHP_IMAGES:
        result = subprocess.run(
            [
                "docker",
                "run",
                "--rm",
                "--network",
                "none",
                "--mount",
                f"type=bind,src={theme},dst=/theme,readonly",
                image,
                "sh",
                "-c",
                RESERVED_THEME_LINT,
            ],
            check=False,
            text=True,
            capture_output=True,
        )
        assert result.returncode == 0, (image, result.returncode, result.stdout, result.stderr)


def markup_runtime(runtime: Runtime, evidence: Path) -> Runtime:
    """A copy of the CLI with the browser SDK next to it, which a markup package's compile needs.

    test-plugin-blocks.py makes the copy (`private_runtime`); it imports this
    module, so it is imported here, when the copy is needed.
    """
    blocks_lane = importlib.import_module("test-plugin-blocks")
    return Runtime(blocks_lane.private_runtime(runtime.entry.parent, evidence), runtime.environment, runtime.entry.name)


def exercise_private_runtime(
    runtime: Runtime,
    first: Path,
    second: Path,
    source: str,
    third_parent: Path,
) -> dict[str, object]:
    build_init_only(runtime, third_parent)
    build_doc_comments(runtime, third_parent)
    build_large_plugin(runtime, third_parent)
    # A plugin's markup package and a theme's templates compile with server HXX from the browser SDK.
    reserved_parent = third_parent / "reserved"
    reserved_parent.mkdir()
    markup = markup_runtime(runtime, reserved_parent)
    build_reserved_slug(markup, reserved_parent)
    build_reserved_theme_slug(markup, reserved_parent)
    first_source = first / "src/typed/news/Site.hx"
    second_source = second / "src/typed/news/Site.hx"
    private_site = ordered_site_source(source, "news", *DECLARED_ORDER)
    first_source.write_text(private_site)
    second_source.write_text(private_site)
    runtime.command(first, "build")
    runtime.command(second, "build")
    assert output_snapshot(first) == output_snapshot(second)
    public_php_files = 6
    private_php_files = 15  # Fourteen classes and their class map, without Haxe's global polyfills (ADR-018).
    assert_php_quality_report(
        runtime,
        first,
        first / "build/wordpress/typed-news",
        public_php_files=public_php_files,
        private_php_files=private_php_files,
        classmap_entries=14,
    )
    first_replay = output_snapshot(first)
    replay = runtime.command(first, "build")
    ownership = next(
        value
        for value in replay
        if value.get("event") == "stage-completed"
        and value.get("stage") == "ownership-publish"
    )
    assert ownership["payload"]["reason"] == "no-op"
    assert output_snapshot(first) == first_replay

    # PHP reserves `print`. So the PHP namespace gets a `_`, and Haxe puts the package typed.print in typed\print_hx.
    third_plan = runtime.scaffold(
        ["new", "plugin", "typed-print", "--project", str(third_parent)]
    )
    third = third_parent / "typed-print"
    third_source = third / "src/typed/print/Site.hx"
    third_source.write_text(ordered_site_source(third_source.read_text(), "pages", *DECLARED_ORDER))
    runtime.command(third, "build")
    assert_php_quality_report(
        runtime,
        third,
        third / "build/wordpress/typed-print",
        public_php_files=public_php_files,
        private_php_files=private_php_files,
        classmap_entries=14,
    )

    first_plugin = first / "build/wordpress/typed-news"
    third_plugin = third / "build/wordpress/typed-print"
    first_emission = json.loads(
        (first / "build/wordpress/.wphx/plugin-emission.json").read_text()
    )
    third_emission = json.loads(
        (third / "build/wordpress/.wphx/plugin-emission.json").read_text()
    )
    first_runtime = first_emission["privateRuntime"]
    third_runtime = third_emission["privateRuntime"]
    assert first_emission["schema"] == "wordpress-hx.plugin-emission.v4"
    assert first_emission["markup"] is None
    assert first_emission["stockHaxePhpFiles"] == 14
    assert first_runtime["classmapEntries"] == 14
    assert first_runtime["privatePhpFileCount"] == private_php_files
    assert not list(first.glob("build/wordpress/**/_polyfills.php"))
    assert first_runtime["privatePhpBytes"] < 163_840
    assert first_runtime["stockFrontPackaged"] is False
    for slug, value in (("typed-news", first_runtime), ("typed-print", third_runtime)):
        prefix, digest = expected_private_prefix(slug)
        assert value["prefix"] == prefix
        assert value["derivationSha256"] == digest
    assert first_runtime["prefix"] != third_runtime["prefix"]

    metadata = {"private/wordpresshx/runtime-manifest.v2.json", "third-party-licenses.txt"}
    for project, plugin, emission in (
        (first, first_plugin, first_emission),
        (third, third_plugin, third_emission),
    ):
        files = sorted(path for path in plugin.rglob("*") if path.is_file())
        paths = [path.relative_to(plugin).as_posix() for path in files]
        assert len(files) == public_php_files + private_php_files + len(metadata), paths
        assert {path for path in paths if not path.endswith(".php")} == metadata
        assert sorted(item["path"] for item in emission["files"]) == sorted(paths)
        assert not any(
            path.name in {"_polyfills.php", "stock-front.php", "composer.json", "composer.lock"}
            or "vendor" in path.parts
            or path.name == "Entry.php"
            for path in files
        )
        root_bytes = str(project).encode()
        assert all(root_bytes not in path.read_bytes() for path in files)
        manifest = json.loads(
            (plugin / "private/wordpresshx/runtime-manifest.v2.json").read_text()
        )
        assert manifest["schema"] == "wordpress-hx.private-runtime-manifest.v2"
        assert manifest["publicBoundary"]["adapterMethods"] == [
            "countInit():void",
            "filterTitle(string,int):string",
            "bracketTitle(string):string",
            "markRed(string):string",
            "markBlue(string):string",
        ]
        assert manifest["composer"]["status"] == "absent-no-runtime-dependencies"
        assert manifest["autoload"]["processIncludePathMutation"] is False
        assert manifest["sbom"]["publicationBlocked"] is True
        assert {component["id"] for component in manifest["sbom"]["components"]} == {
            "haxe-4.3.7-stdlib",
            "project-private-haxe",
            "repository-original-work",
        }
        assert sum(
            path.stat().st_size for path in files if path.suffix == ".php"
        ) < 409_600
        bridge = (plugin / "includes/PrivateBridge.php").read_text()
        namespace, marker = ("Typed\\News", "news") if project == first else ("Typed\\Print_", "pages")
        for line in expected_adapter_lines(namespace):
            assert line in bridge.splitlines(), line
        assert (plugin / "includes/register-adapters.php").read_text() == expected_registrations(
            namespace
        ) + expected_order_registrations(namespace, marker, DECLARED_ORDER)
        runtime_start = (plugin / "includes/runtime.php").read_text()
        assert "WPHX5202 WordPressHx private runtime rejected its class map." in runtime_start
        assert "WPHX5202 WordPressHx private runtime could not register its class map." in runtime_start
        # The loader starts the runtime through includes/runtime.php and registers nothing when it cannot start.
        loader = (plugin / "includes/autoload.php").read_text()
        assert loader.startswith(
            "<?php\n\ndeclare(strict_types=1);\n\n"
            "if ( ! defined( 'ABSPATH' ) ) {\n\treturn false;\n}\n"
            "if ( true !== ( require __DIR__ . '/runtime.php' ) ) {\n\treturn false;\n}\n"
        ), loader

    reject_invalid_private_classmap(first_plugin)

    # The second typed-news project, with the two same-priority callbacks
    # swapped in its hooks list and nothing else changed. Its generated PHP
    # adds them in the new order; the WordPress lane below installs it in place
    # of the first build.
    second_source.write_text(ordered_site_source(source, "news", *SWAPPED_ORDER))
    runtime.command(second, "build")
    swapped_plugin = second / "build/wordpress/typed-news"
    assert (swapped_plugin / "includes/register-adapters.php").read_text() == expected_registrations(
        "Typed\\News"
    ) + expected_order_registrations("Typed\\News", "news", SWAPPED_ORDER)

    first_bridge = "Typed\\News\\PrivateBridge"
    third_bridge = "Typed\\Print_\\PrivateBridge"
    assert first_runtime["privateClasses"] == [first_runtime["prefix"].replace(".", "\\") + "\\typed\\news\\Site"]
    assert third_runtime["privateClasses"] == [third_runtime["prefix"].replace(".", "\\") + "\\typed\\print_hx\\Site"]
    first_private = first_runtime["privateClasses"][0]
    third_private = third_runtime["privateClasses"][0]
    # Outside WordPress the stub never fires init, so each filterTitle sees initCalls == 0.
    matrix = private_php_matrix(
        first_plugin,
        third_plugin,
        first_bridge,
        third_bridge,
        first_private,
        third_private,
        "seed:news0:pages0",
    )
    # In WordPress, priority 5 runs before the default priority 10, and plugins
    # load in alphabetical order (typed-news, then typed-print). init fires once
    # before the probe applies the_title. So: [seed] -> [[seed]] -> ...:news1 -> ...:pages1.
    # Removing typed-news' bracketTitle at its exact priority leaves one pair of brackets.
    expected_title = "[[seed]]:news1:pages1"
    expected_after_removal = "[seed]:news1:pages1"
    # WordPress runs the callbacks of one priority in the order add_filter
    # added them, which is the order of the hooks list. Each appends its color.
    # Only typed-news is swapped; typed-print keeps its order.
    expected_order = {
        "declared": {"typed_news_order": "red;blue;", "typed_pages_order": "red;blue;"},
        "swapped": {"typed_news_order": "blue;red;", "typed_pages_order": "red;blue;"},
    }
    wordpress = subprocess.run(
        [
            "bash",
            str(ROOT / "scripts/scaffold/test-plugin-private-wordpress.sh"),
            str(first_plugin),
            "typed-news",
            "Typed\\News\\Bootstrap",
            first_bridge,
            first_private,
            str(third_plugin),
            "typed-print",
            "Typed\\Print_\\Bootstrap",
            third_bridge,
            third_private,
            expected_title,
            expected_after_removal,
            json.dumps(expected_loose_calls(), sort_keys=True),
            # Stock Haxe's Boot class in each private namespace: the error
            # probe requires both to have booted.
            first_runtime["prefix"].replace(".", "\\") + "\\php\\Boot",
            third_runtime["prefix"].replace(".", "\\") + "\\php\\Boot",
            str(swapped_plugin),
            json.dumps(expected_order, sort_keys=True),
        ],
        check=True,
        text=True,
        stdout=subprocess.PIPE,
    )
    wordpress_summary = json.loads(wordpress.stdout.splitlines()[-1])
    assert wordpress_summary["outcome"] == "passed"
    assert wordpress_summary["errorHandling"]["outcome"] == "passed"
    assert wordpress_summary["errorHandling"]["runtimeRequirements"]["outcome"] == "passed"
    assert wordpress_summary["hookOrder"] == expected_order
    assert third_plan["kind"] == "plugin"
    return {
        "schema": "wordpress-hx.sdk024-private-runtime-result.v1",
        "classmapEntries": first_runtime["classmapEntries"],
        "deterministicSameIdentity": "byte-identical",
        "privatePhpBytes": first_runtime["privatePhpBytes"],
        "privatePhpFiles": first_runtime["privatePhpFileCount"],
        "phpMatrix": matrix,
        "prefixesDistinct": True,
        "stockFrontPackaged": False,
        "wordpress": wordpress_summary,
        "outcome": "passed",
    }


def strict_haxe_scan() -> None:
    paths = [
        ROOT / "packages/cli/project-api",
        ROOT / "packages/cli/src/wordpresshx/cli/closedjson/JsonDocument.hx",
        ROOT / "packages/cli/src/wordpresshx/cli/generatedoutput",
        ROOT / "packages/cli/src/wordpresshx/cli/scaffold",
        ROOT / "packages/cli/src/wordpresshx/cli/project/CompilerRunner.hx",
        ROOT / "packages/cli/src/wordpresshx/cli/project/ProjectBuild.hx",
    ]
    paths.extend(sorted((ROOT / "packages/cli/src/wordpresshx/cli/project").glob("Plugin*.hx")))
    paths.extend(
        ROOT / "packages/cli/src/wordpresshx/cli/project/development" / name
        for name in (
            "DevelopmentPlan.hx",
            "DevelopmentPlanReader.hx",
            "DevelopmentPlugin.hx",
            "DevelopmentProject.hx",
            "ReadinessProbe.hx",
            "WordPressBootstrapAdapter.hx",
            "WordPressProvider.hx",
            "WordPressReloadAdapter.hx",
        )
    )
    for root in paths:
        candidates = [root] if root.is_file() else sorted(root.rglob("*.hx"))
        for path in candidates:
            source = path.read_text()
            pattern = re.compile(r"\b(?:" + "|".join(FORBIDDEN_HAXE) + r")\b")
            match = pattern.search(source)
            assert match is None, f"{path} contains forbidden Haxe token {match.group(0)}"


def dev_cycle(
    runtime: Runtime,
    project: Path,
    source_path: Path,
    stable_source: str,
    root_php: Path,
) -> None:
    session = DevSession(runtime, project)
    try:
        initial_index, _ = session.wait_for(
            "build-published",
            predicate=lambda value: value["payload"].get("generation") == 1,
        )
        assert "Version: 1.2.3" in root_php.read_text()
        changed_source = stable_source.replace(
            'version: "1.2.3"', 'version: "1.2.4"'
        )
        assert changed_source != stable_source
        source_path.write_text(changed_source)
        change_index, _ = session.wait_for("change-detected", after=initial_index + 1)
        second_index, _ = session.wait_for(
            "build-published",
            after=change_index + 1,
            predicate=lambda value: value["payload"].get("generation") == 2,
        )
        assert "Version: 1.2.4" in root_php.read_text()
        source_path.write_text(stable_source)
        third_change_index, _ = session.wait_for(
            "change-detected", after=second_index + 1
        )
        session.wait_for(
            "build-published",
            after=third_change_index + 1,
            predicate=lambda value: value["payload"].get("generation") == 3,
        )
        assert "Version: 1.2.3" in root_php.read_text()
        assert not [
            value for value in session.events if value["event"] == "service-starting"
        ]
    finally:
        session.stop()
    runtime.positive += 1


def reject_unowned_plugin_entry(
    runtime: Runtime, project: Path, plugin: Path
) -> None:
    unowned = plugin / "unowned-development-input.txt"
    unowned.write_text("must not enter the inferred provider\n")
    session = DevSession(runtime, project, services=True)
    try:
        session.wait_for(
            "diagnostic",
            predicate=lambda value: value["payload"]
            .get("diagnostic", {})
            .get("code")
            == "WPHX2332",
            timeout=60,
        )
        session.wait_for("watch-ready", timeout=30)
        assert not [
            value for value in session.events if value["event"] == "service-starting"
        ]
    finally:
        session.stop(timeout=30)
        unowned.unlink()


# A page in the site's document root that loads WordPress and asks it for a plugin file's URL the way
# generated code does for the scripts it enqueues: plugins_url($file, dirname(__DIR__) . '/<slug>.php')
# from the plugin's includes/ folder, whose __DIR__ is the real path inside the live copy.
PLUGIN_URL_PROBE = r"""<?php
require __DIR__ . '/wp-load.php';
$includes = realpath(WP_PLUGIN_DIR . '/typed-news/includes');
$main = dirname($includes) . '/typed-news.php';
header('Content-Type: application/json');
echo json_encode(['main' => $main, 'basename' => plugin_basename($main), 'url' => plugins_url('includes/autoload.php', $main)]);
"""


def assert_plugin_url_served(wordpress_container: str, origin: str) -> None:
    """WordPress maps the live copy's real paths back to wp-content/plugins/typed-news/, and Apache serves that URL through the link."""
    probe = "/var/www/html/wordpresshx-plugin-url-probe.php"
    subprocess.run(
        ["docker", "exec", "-i", wordpress_container, "sh", "-c", f"cat >{probe} && chmod 0644 {probe}"],
        input=PLUGIN_URL_PROBE,
        text=True,
        check=True,
    )
    try:
        status, body = http_get(origin + "/wordpresshx-plugin-url-probe.php")
        assert status == 200, (status, body)
        mapped = json.loads(body)
        assert re.fullmatch(r"/opt/wordpresshx/plugin/g-[0-9a-f]{16}/typed-news\.php", mapped["main"]), mapped
        assert mapped["basename"] == "typed-news/typed-news.php", mapped
        assert mapped["url"] == origin + "/wp-content/plugins/typed-news/includes/autoload.php", mapped
        # Apache runs that file through the link: it prints nothing. A missing path would get a WordPress
        # page instead, because the site's rewrite rules send it to index.php.
        assert http_get(mapped["url"]) == (200, b"")
    finally:
        subprocess.run(["docker", "exec", wordpress_container, "rm", "-f", probe], check=True)


def assert_live_copy(generations: Path, plugin: Path, wordpress_container: str) -> str:
    """The copy that `current` names holds exactly the published plugin, and the site links its plugin folder to it."""
    name = (generations / "current").read_text()
    assert re.fullmatch(r"g-[0-9a-f]{16}\n", name) is not None, name
    name = name.rstrip("\n")
    copy = generations / name
    assert snapshot(copy) == snapshot(plugin), "the site's copy differs from the published plugin"
    link = subprocess.run(
        ["docker", "exec", wordpress_container, "readlink", "/var/www/html/wp-content/plugins/typed-news"],
        text=True,
        capture_output=True,
        check=True,
    ).stdout
    assert link == f"/opt/wordpresshx/plugin/{name}\n", link
    return name


def docker_resource_ids(project_name: str, kind: str) -> list[str]:
    if kind == "container":
        arguments = ["docker", "ps", "--all", "--quiet"]
    elif kind in ("network", "volume"):
        arguments = ["docker", kind, "ls", "--quiet"]
    else:
        raise AssertionError(f"unknown Docker resource kind: {kind}")
    result = subprocess.run(
        [
            *arguments,
            "--filter",
            f"label=com.docker.compose.project={project_name}",
        ],
        text=True,
        capture_output=True,
        check=True,
    )
    return sorted(line for line in result.stdout.splitlines() if line)


def container_volume_names(container_ids: list[str]) -> list[str]:
    result: set[str] = set()
    for container_id in container_ids:
        inspected = subprocess.run(
            ["docker", "inspect", container_id],
            text=True,
            capture_output=True,
            check=True,
        )
        records = json.loads(inspected.stdout)
        assert len(records) == 1
        for mount in records[0]["Mounts"]:
            if mount["Type"] == "volume":
                result.add(mount["Name"])
    return sorted(result)


def assert_site_kept(project_name: str, volume_names: list[str]) -> None:
    """After a stop, the site's containers and network are gone and its volumes are kept."""
    for kind in ("container", "network"):
        assert docker_resource_ids(project_name, kind) == [], (
            f"owned Docker {kind} resources survived shutdown"
        )
    kept = subprocess.run(
        [
            "docker",
            "volume",
            "ls",
            "--format",
            "{{.Name}}",
            "--filter",
            f"label=com.docker.compose.project={project_name}",
        ],
        text=True,
        capture_output=True,
        check=True,
    )
    assert sorted(kept.stdout.split()) == volume_names, (kept.stdout, volume_names)


@contextlib.contextmanager
def hold_port(port: int):
    """Keep a loopback port taken, the way another program would."""
    holder = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    try:
        try:
            holder.bind(("127.0.0.1", port))
            holder.listen()
        except OSError:
            pass  # Another program holds it already.
        yield
    finally:
        holder.close()


def remove_site(project: Path, project_name: str) -> None:
    """Test cleanup: delete the site's volumes and stored passwords, which a stop keeps."""
    subprocess.run(
        ["docker", "compose", "--project-name", project_name, "down", "--volumes"],
        cwd=project / ".wphx/runtime",
        text=True,
        capture_output=True,
        check=True,
    )
    (project / ".wphx/runtime" / f"{project_name}.site.json").unlink(missing_ok=True)
    assert_docker_cleanup(project_name, [])


def assert_docker_cleanup(project_name: str, volume_names: list[str]) -> None:
    for kind in ("container", "network", "volume"):
        assert docker_resource_ids(project_name, kind) == [], (
            f"owned Docker {kind} resources survived shutdown"
        )
    for volume_name in volume_names:
        inspected = subprocess.run(
            ["docker", "volume", "inspect", volume_name],
            text=True,
            capture_output=True,
            check=False,
        )
        assert inspected.returncode != 0, (
            f"owned Docker volume survived shutdown: {volume_name}"
        )


# The WordPress image copies WordPress into /var/www/html and only then writes
# wp-config.php: the shell creates the file empty and awk fills it while it
# reads random bytes for each secret key. This shell script lays out such a
# site in the image, with the main file of the live plugin copy (below
# /opt/wordpresshx/plugin, where wphx dev mounts the copies) and the reload
# mu-plugin as empty files, and runs the generated health check and the generated
# bootstrap against wp-config.php in each state. It prints one line per
# observation. The bootstrap runs without a network, so once it stops waiting
# it loads WordPress and stops at the database connection.
CONFIG_READINESS_SCRIPT = r"""
set -eu
cp -a /usr/src/wordpress/. /var/www/html/
mkdir -p /var/www/html/wp-content/mu-plugins /opt/wordpresshx/plugin/g-0123456789abcdef
: >/var/www/html/wp-content/mu-plugins/wordpresshx-dev-reload.php
printf 'g-0123456789abcdef\n' >/opt/wordpresshx/plugin/current
: >"/opt/wordpresshx/plugin/g-0123456789abcdef/$(basename "$WPHX_INTERNAL_WORDPRESS_PLUGIN_ENTRY")"
template=/usr/src/wordpress/wp-config-docker.php
config=/var/www/html/wp-config.php
health() {
  if php -r "$WPHX_TEST_HEALTH_SOURCE" >/dev/null 2>&1; then
    echo "health $1 ready"
  else
    echo "health $1 waiting"
  fi
}
: >"$config"
health empty
head -c 4096 "$template" >"$config"
health partial
head -n "$(($(wc -l <"$template") - 1))" "$template" >"$config"
health without-last-line
cp "$template" "$config"
health complete

head -c 4096 "$template" >"$config"
printf '%s' "$WPHX_TEST_BOOTSTRAP_SOURCE" >/tmp/dev-bootstrap.php
php /tmp/dev-bootstrap.php >/tmp/bootstrap.out 2>&1 &
bootstrap=$!
sleep 3
if kill -0 "$bootstrap" 2>/dev/null; then
  echo "bootstrap partial waiting"
else
  echo "bootstrap partial stopped"
fi
cp "$template" "$config"
tries=0
while kill -0 "$bootstrap" 2>/dev/null && [ "$tries" -lt 300 ]; do
  sleep 0.1
  tries=$((tries + 1))
done
if kill -0 "$bootstrap" 2>/dev/null; then
  kill "$bootstrap"
  echo "bootstrap complete waiting"
elif grep -q "Error establishing a database connection" /tmp/bootstrap.out; then
  echo "bootstrap complete loaded"
else
  echo "bootstrap complete failed"
  cat /tmp/bootstrap.out >&2
fi
"""


def assert_waits_for_complete_config(
    image: str, health_source: str, bootstrap_source: str, plugin_entry: str
) -> None:
    """Neither the health check nor the bootstrap may count WordPress as ready until wp-config.php is complete."""
    result = subprocess.run(
        [
            "docker",
            "run",
            "--rm",
            "--network",
            "none",
            "--entrypoint",
            "sh",
            "--env",
            "WPHX_TEST_HEALTH_SOURCE",
            "--env",
            "WPHX_TEST_BOOTSTRAP_SOURCE",
            "--env",
            "WPHX_INTERNAL_WORDPRESS_PLUGIN_ENTRY",
            "--env",
            "WPHX_INTERNAL_WORDPRESS_SITE_URL=http://127.0.0.1:8080",
            "--env",
            "WPHX_INTERNAL_WORDPRESS_SITE_TITLE=typed-news",
            "--env",
            "WPHX_INTERNAL_WORDPRESS_ADMIN_PASSWORD=" + "0" * 64,
            image,
            "-c",
            CONFIG_READINESS_SCRIPT,
        ],
        env={
            **os.environ,
            "WPHX_TEST_HEALTH_SOURCE": health_source,
            "WPHX_TEST_BOOTSTRAP_SOURCE": bootstrap_source,
            "WPHX_INTERNAL_WORDPRESS_PLUGIN_ENTRY": plugin_entry,
        },
        text=True,
        capture_output=True,
        timeout=120,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    assert result.stdout.splitlines() == [
        "health empty waiting",
        "health partial waiting",
        "health without-last-line waiting",
        "health complete ready",
        "bootstrap partial waiting",
        "bootstrap complete loaded",
    ], (result.stdout, result.stderr)


class KeptSite(NamedTuple):
    """What the first dev session left in its site, for the next sessions to find."""

    compose_project: str
    volume_names: list[str]
    origin: str
    password: str
    admin: WordPressAdmin
    post_id: int
    post_title: str
    media_path: str
    media_bytes: bytes


def add_site_content(origin: str, password: str) -> tuple[WordPressAdmin, int, str, str, bytes]:
    """Log in as the printed administrator, publish a post and upload a file."""
    admin = WordPressAdmin(origin, "wordpresshx_admin", password)
    assert admin.logged_in, "the printed admin password did not log in"
    title = "Kept across restarts"
    post = admin.rest(
        "/wp/v2/posts",
        json.dumps({"title": title, "status": "publish", "content": "typed news"}).encode(),
        {"Content-Type": "application/json"},
    )
    media_bytes = b"wphx dev keeps uploads\n"
    media = admin.rest(
        "/wp/v2/media",
        media_bytes,
        {
            "Content-Type": "text/plain",
            "Content-Disposition": "attachment; filename=wphx-kept.txt",
        },
    )
    media_path = urllib.parse.urlsplit(str(media["source_url"])).path
    assert media_path.startswith("/wp-content/uploads/"), media_path
    assert http_get(origin + media_path) == (200, media_bytes)
    post_id = post["id"]
    assert isinstance(post_id, int)
    return admin, post_id, title, media_path, media_bytes


def site_secrets(project: Path, compose_project: str) -> list[str]:
    """The secrets wphx dev stores for the site, in its private file."""
    path = project / ".wphx/runtime" / f"{compose_project}.site.json"
    assert stat.S_IMODE(path.stat().st_mode) == 0o600
    record = json.loads(path.read_text())
    return [value for value in record.values() if isinstance(value, str) and len(value) >= 32]


def real_wordpress_dev_cycle(
    runtime: Runtime,
    project: Path,
    source_path: Path,
    stable_source: str,
    root_php: Path,
    plugin: Path,
) -> KeptSite:
    secret = "wordpresshx-sdk044-private-database-secret"
    previous_secret = runtime.environment.get("WP_DB_PASSWORD")
    runtime.environment["WP_DB_PASSWORD"] = secret
    session = DevSession(runtime, project, services=True)
    reload_probe: ReloadProbe | None = None
    compose_project = ""
    volume_names: list[str] = []
    admin_password = ""
    ready_url = ""
    content: tuple[WordPressAdmin, int, str, str, bytes] | None = None
    wordpress_image = ""
    wordpress_health_source = ""
    bootstrap_source = ""
    try:
        initial_index, _ = session.wait_for(
            "build-published",
            predicate=lambda value: value["payload"].get("generation") == 1,
            timeout=60,
        )
        starting_index, starting = session.wait_for(
            "service-starting",
            after=initial_index + 1,
            predicate=lambda value: value["payload"].get("serviceId")
            == "wordpress",
            timeout=60,
        )
        assert starting["payload"]["serviceKind"] == "wordpress"
        assert starting["payload"]["readiness"] == "http"
        assert starting["payload"]["timeoutMs"] == 240000
        ready_index, ready = session.wait_for(
            "service-ready",
            after=starting_index + 1,
            predicate=lambda value: value["payload"].get("serviceId")
            == "wordpress",
            timeout=300,
        )
        session.wait_for("watch-ready", after=ready_index + 1, timeout=30)
        ready_url = ready["payload"]["url"]
        assert isinstance(ready_url, str)
        assert ready["payload"]["reload"] == "full-page"
        assert ready["payload"]["readiness"] == "http"
        # The admin login of the site that wphx dev installed, for the developer.
        admin_login = ready["payload"]["adminLogin"]
        assert admin_login["url"] == ready_url.rstrip("/") + "/wp-admin/", admin_login
        assert admin_login["user"] == "wordpresshx_admin", admin_login
        assert re.fullmatch(r"[0-9a-f]{64}", admin_login["password"]) is not None
        admin_password = admin_login["password"]

        request = urllib.request.Request(ready_url, headers={"Cache-Control": "no-cache"})
        with urllib.request.urlopen(request, timeout=20) as response:
            assert response.status == 200
            assert response.headers["X-WordPressHx-Plugin"] == (
                "typed-news/typed-news.php"
            ), dict(response.headers.items())
            page = response.read().decode("utf-8")
        assert re.search(r"<title>typed-news(?:\s|&|<)", page) is not None
        reload_match = re.search(
            r'<script src="([^"]+)" data-wordpresshx-reload-events="([^"]+)" async></script>',
            page,
        )
        assert reload_match is not None
        reload_client_url, reload_events_url = reload_match.groups()
        assert reload_client_url.startswith("http://127.0.0.1:")
        assert reload_events_url.startswith("http://127.0.0.1:")
        assert "/wordpresshx/reload/" in reload_client_url
        assert "/wordpresshx/reload/" in reload_events_url

        runtime_directory = project / ".wphx/runtime"
        compose_files = list(runtime_directory.glob("wphx-*.compose.json"))
        plugin_directories = list(runtime_directory.glob("wphx-*.mu-plugins"))
        bootstrap_files = list(runtime_directory.glob("wphx-*.bootstrap.php"))
        generation_directories = list(runtime_directory.glob("wphx-*.plugin"))
        assert len(compose_files) == 1
        assert len(plugin_directories) == 1
        assert len(bootstrap_files) == 1
        assert len(generation_directories) == 1
        generations = generation_directories[0]
        compose_path = compose_files[0]
        private_directory = plugin_directories[0]
        reload_path = private_directory / "wordpresshx-dev-reload.php"
        bootstrap_path = bootstrap_files[0]
        assert stat.S_IMODE(compose_path.stat().st_mode) == 0o600
        assert stat.S_IMODE(private_directory.stat().st_mode) == 0o755
        assert stat.S_IMODE(reload_path.stat().st_mode) == 0o644
        assert stat.S_IMODE(bootstrap_path.stat().st_mode) == 0o600
        assert reload_path.read_text().rstrip().endswith("})();")
        assert "add_action('send_headers'" in reload_path.read_text()
        compose_bytes = compose_path.read_bytes()
        compose = json.loads(compose_bytes)
        assert compose_bytes == canonical(compose)
        assert secret.encode() not in compose_bytes
        assert b"/wordpresshx/reload/" not in compose_bytes
        assert set(compose) == {"networks", "services", "volumes"}
        assert set(compose["services"]) == {"bootstrap", "database", "wordpress"}
        assert compose["networks"]["default"]["labels"][
            "dev.wordpresshx.owned"
        ] == "true"
        # The WordPress files, wp-content and the database; a stop keeps all three.
        assert len(compose["volumes"]) == 3, compose["volumes"]
        for declared in compose["volumes"].values():
            assert declared["labels"]["dev.wordpresshx.owned"] == "true"
        wordpress = compose["services"]["wordpress"]
        bootstrap = compose["services"]["bootstrap"]
        assert wordpress["ports"][0].startswith("127.0.0.1:")
        assert bootstrap["entrypoint"] == ["php"]
        assert bootstrap["command"] == ["/opt/wordpresshx/dev-bootstrap.php"]
        assert bootstrap["depends_on"]["wordpress"]["condition"] == (
            "service_healthy"
        )
        assert wordpress["healthcheck"]["test"][:3] == ["CMD", "php", "-r"]
        wordpress_health_source = wordpress["healthcheck"]["test"][3]
        for required_path in (
            "/var/www/html/wp-load.php",
            "/var/www/html/wp-config.php",
            "/var/www/html/wp-settings.php",
            "/var/www/html/wp-includes/version.php",
            "/var/www/html/wp-admin/includes/upgrade.php",
            "/var/www/html/wp-admin/includes/plugin.php",
            "/var/www/html/wp-content/mu-plugins/wordpresshx-dev-reload.php",
            # The main file of the plugin copy that `current` names: the link in wp-content/plugins comes later.
            "'/opt/wordpresshx/plugin/current'",
            "'typed-news.php'",
        ):
            assert required_path in wordpress_health_source
        assert wordpress["environment"]["WORDPRESS_DB_PASSWORD"] == (
            "${WPHX_INTERNAL_WORDPRESS_DB_PASSWORD:?required}"
        )
        assert bootstrap["environment"][
            "WPHX_INTERNAL_WORDPRESS_ADMIN_PASSWORD"
        ] == "${WPHX_INTERNAL_WORDPRESS_ADMIN_PASSWORD:?required}"
        wordpress_mounts = {value["target"]: value for value in wordpress["volumes"]}
        bootstrap_mounts = {value["target"]: value for value in bootstrap["volumes"]}
        # The site runs copies of the published plugin, never build/wordpress/typed-news itself, which a
        # publish changes one file at a time.
        assert "/var/www/html/wp-content/plugins/typed-news" not in wordpress_mounts
        assert str(plugin.resolve()) not in [value.get("source") for value in wordpress["volumes"]]
        plugin_target = "/opt/wordpresshx/plugin"
        assert wordpress_mounts[plugin_target] == {
            "read_only": True,
            "source": str(generations.resolve()),
            "target": plugin_target,
            "type": "bind",
        }
        assert bootstrap_mounts[plugin_target] == wordpress_mounts[plugin_target]
        assert bootstrap["environment"]["WPHX_DEV_PLUGIN_ENTRY"] == (
            "${WPHX_INTERNAL_WORDPRESS_PLUGIN_ENTRY:?required}"
        )
        reload_target = "/var/www/html/wp-content/mu-plugins"
        assert wordpress_mounts[reload_target] == {
            "read_only": True,
            "source": str(private_directory.resolve()),
            "target": reload_target,
            "type": "bind",
        }
        assert bootstrap_mounts[reload_target] == wordpress_mounts[reload_target]
        assert bootstrap_mounts["/opt/wordpresshx/dev-bootstrap.php"][
            "read_only"
        ] is True
        wordpress_image = wordpress["image"]
        bootstrap_source = bootstrap_path.read_text()
        # The stored passwords reach the containers only through the environment.
        for stored in site_secrets(project, compose_path.name.removesuffix(".compose.json")):
            assert stored.encode() not in compose_bytes
            assert stored not in bootstrap_source
        for private_php in (reload_path, bootstrap_path):
            lint = subprocess.run(
                ["php", "-l", str(private_php)],
                text=True,
                capture_output=True,
                check=False,
            )
            assert lint.returncode == 0, lint.stderr

        compose_project = compose_path.name.removesuffix(".compose.json")
        container_ids = docker_resource_ids(compose_project, "container")
        assert len(container_ids) == 3
        wordpress_container = compose_project + "-wordpress-1"
        initial_copy = assert_live_copy(generations, plugin, wordpress_container)
        assert_plugin_url_served(wordpress_container, ready_url.rstrip("/"))
        assert len(docker_resource_ids(compose_project, "network")) == 1
        assert len(docker_resource_ids(compose_project, "volume")) >= 1
        volume_names = container_volume_names(container_ids)
        assert volume_names

        origin = ready_url.rstrip("/")
        reload_probe = ReloadProbe(reload_events_url, origin)
        reload_probe.wait_connected()
        initial_plugin_bytes = root_php.read_bytes()
        failed_source = stable_source.replace(
            'version: "1.2.3"', 'version: "1.2.3", unknown: "no"'
        )
        assert failed_source != stable_source
        failed_start = len(session.events)
        source_path.write_text(failed_source)
        session.wait_for("change-detected", after=failed_start, timeout=30)
        # An unknown WordPress.plugin option: the check reports its own code (PluginErrors.UnknownPluginOption).
        session.wait_for(
            "diagnostic",
            after=failed_start,
            predicate=lambda value: value["payload"]
            .get("diagnostic", {})
            .get("code")
            == "WPHX7007",
            timeout=60,
        )
        retained_index, _ = session.wait_for(
            "build-retained", after=failed_start, timeout=30
        )
        assert root_php.read_bytes() == initial_plugin_bytes
        reload_probe.assert_quiet(1.0)

        changed_source = stable_source.replace(
            'version: "1.2.3"', 'version: "1.2.4"'
        )
        assert changed_source != stable_source
        source_path.write_text(changed_source)
        change_index, _ = session.wait_for(
            "change-detected", after=retained_index + 1, timeout=30
        )
        published_index, _ = session.wait_for(
            "build-published",
            after=change_index + 1,
            predicate=lambda value: value["payload"].get("generation") == 2,
            timeout=60,
        )
        _, reload_event = session.wait_for(
            "reload-requested",
            after=published_index + 1,
            predicate=lambda value: value["payload"].get("serviceId")
            == "wordpress",
            timeout=30,
        )
        assert reload_event["payload"]["reason"] == (
            "complete ownership transaction published"
        )
        reload_probe.wait_reload()
        assert "Version: 1.2.4" in root_php.read_text()
        # The publish gave the site a new copy, which the next request links.
        with urllib.request.urlopen(urllib.request.Request(ready_url, headers={"Cache-Control": "no-cache"}), timeout=20) as response:
            assert response.status == 200
        changed_copy = assert_live_copy(generations, plugin, wordpress_container)
        assert changed_copy != initial_copy
        assert "Version: 1.2.4" in (generations / changed_copy / "typed-news.php").read_text()

        # A copy that fails (here, a read-only folder of copies) keeps the site on its copy, reports
        # WPHX2335 and asks for no reload. The next build, here one that changes no plugin file,
        # copies the plugin again and reloads. Root writes into a read-only folder, so root skips it.
        if os.geteuid() != 0:
            failing_source = stable_source.replace('version: "1.2.3"', 'version: "1.2.5"')
            assert failing_source != stable_source
            generations.chmod(0o555)
            try:
                failing_start = len(session.events)
                source_path.write_text(failing_source)
                session.wait_for(
                    "diagnostic",
                    after=failing_start,
                    predicate=lambda value: value["payload"].get("diagnostic", {}).get("code") == "WPHX2335",
                    timeout=60,
                )
                assert "Version: 1.2.5" in root_php.read_text()
                assert (generations / "current").read_text() == changed_copy + "\n"
                assert not [
                    value
                    for value in session.events[failing_start:]
                    if value["event"] == "reload-requested"
                ]
                reload_probe.assert_quiet(1.0)
            finally:
                generations.chmod(0o755)
            published_plugin = snapshot(plugin)
            retry_start = len(session.events)
            source_path.write_text(failing_source + "\n// wphx dev copies the plugin again after this build\n")
            # The build changes no plugin file: only the earlier failure makes it copy and reload.
            session.wait_for("build-published", after=retry_start, timeout=60)
            assert snapshot(plugin) == published_plugin
            session.wait_for("reload-requested", after=retry_start, timeout=60)
            reload_probe.wait_reload()
            with urllib.request.urlopen(urllib.request.Request(ready_url, headers={"Cache-Control": "no-cache"}), timeout=20) as response:
                assert response.status == 200
            retried_copy = assert_live_copy(generations, plugin, wordpress_container)
            assert "Version: 1.2.5" in (generations / retried_copy / "typed-news.php").read_text()
        assert docker_resource_ids(compose_project, "container") == container_ids
        assert [
            value
            for value in session.events
            if value["event"] == "service-starting"
            and value["payload"].get("serviceId") == "wordpress"
        ] == [starting]
        assert not [
            value
            for value in session.events
            if value["event"] == "service-stopped"
            and value["payload"].get("serviceId") == "wordpress"
        ]

        content = add_site_content(origin, admin_password)

        serialized_events = "".join(session.stdout_lines).encode()
        assert secret.encode() not in serialized_events
        # The admin password is printed; the database passwords are not.
        for stored in site_secrets(project, compose_project):
            if stored != admin_password:
                assert stored.encode() not in serialized_events
        assert str(compose_path).encode() not in serialized_events
        for root_name in ("build", "dist"):
            for value in snapshot(project / root_name).values():
                if value[0] == "file":
                    assert secret.encode() not in value[2]
                    assert b"/wordpresshx/reload/" not in value[2]
    finally:
        if reload_probe is not None:
            reload_probe.begin_stop()
        try:
            session.stop(timeout=60)
        finally:
            if reload_probe is not None:
                reload_probe.stop()
            source_path.write_text(stable_source)
            if previous_secret is None:
                runtime.environment.pop("WP_DB_PASSWORD", None)
            else:
                runtime.environment["WP_DB_PASSWORD"] = previous_secret

    assert compose_project
    assert content is not None
    assert_site_kept(compose_project, volume_names)
    assert_waits_for_complete_config(
        wordpress_image,
        wordpress_health_source,
        bootstrap_source,
        "typed-news/typed-news.php",
    )
    runtime_directory = project / ".wphx/runtime"
    # wphx dev leaves nothing behind there except the site's stored passwords,
    # the passing PHP quality result that its published builds store for the
    # next build to reuse, the PHP quality gate's cache (php-quality/), which
    # its gate runs keep for the next run, and the editor configuration (ide/),
    # which wphx new, wphx build and wphx dev write.
    leftovers = sorted(path.name for path in runtime_directory.iterdir())
    site_file = f"{compose_project}.site.json"
    kept = [name for name in leftovers if name not in ("php-quality", "php-quality-reuse.json")]
    assert kept == ["ide", site_file], leftovers
    positive_before_restore = runtime.positive
    runtime.command(project, "build")
    runtime.positive = positive_before_restore
    assert "Version: 1.2.3" in root_php.read_text()
    return KeptSite(compose_project, volume_names, ready_url.rstrip("/"), admin_password, *content)


def search_posts(origin: str, text: str) -> list[object]:
    status, body = http_get(origin + "/?rest_route=/wp/v2/posts&search=" + urllib.parse.quote(text))
    assert status == 200, (status, body)
    found = json.loads(body)
    assert isinstance(found, list)
    return found


def wait_for_site(session: DevSession) -> dict[str, object]:
    _, ready = session.wait_for(
        "service-ready",
        predicate=lambda value: value["payload"].get("serviceId") == "wordpress",
        timeout=300,
    )
    session.wait_for("watch-ready", timeout=30)
    return ready["payload"]


def real_wordpress_site_kept(runtime: Runtime, project: Path, site: KeptSite) -> None:
    """A restart finds the same site; --fresh starts an empty one with a new password."""
    # --fresh resets the site that wphx dev starts, so it needs dev with services.
    runtime.invoke(["build", "--fresh", "--project", str(project)], expected=2)
    runtime.invoke(["dev", "--fresh", "--services=none", "--project", str(project)], expected=2)

    # Without its stored passwords the site cannot start, and wphx dev must
    # not delete its volumes to make a new one: it reports WPHX2334.
    runtime_directory = project / ".wphx/runtime"
    site_file = runtime_directory / f"{site.compose_project}.site.json"
    hidden = runtime_directory / "hidden-site.json"
    site_file.rename(hidden)
    try:
        session = DevSession(runtime, project, services=True)
        try:
            session.wait_for(
                "diagnostic",
                predicate=lambda value: value["payload"].get("diagnostic", {}).get("code") == "WPHX2334",
                timeout=120,
            )
            session.wait_for("watch-ready", timeout=30)
        finally:
            session.stop(timeout=60)
        assert_site_kept(site.compose_project, site.volume_names)
        assert not site_file.exists(), "wphx dev wrote new site passwords after WPHX2334"
    finally:
        hidden.replace(site_file)

    # What a wphx dev that was killed leaves: its lock, naming a process that
    # has ended, and its Compose file. Neither may stop the next start.
    ended = subprocess.Popen(["true"])
    ended.wait()
    (runtime_directory / f"{site.compose_project}.lock").write_text(f"{ended.pid}\n")
    (runtime_directory / f"{site.compose_project}.compose.json").write_text("left by a killed wphx dev\n")

    session = DevSession(runtime, project, services=True)
    try:
        ready = wait_for_site(session)
        login = ready["adminLogin"]
        assert login["password"] == site.password, "a restart changed the admin password"
        origin = str(ready["url"]).rstrip("/")
        # The site keeps its port, also when the default port is free again.
        assert origin == site.origin, (origin, site.origin)
        # The browser that logged in during the first session is still logged in.
        assert site.admin.still_logged_in(origin), "a restart logged the administrator out"
        assert WordPressAdmin(origin, "wordpresshx_admin", site.password).logged_in
        status, body = http_get(origin + f"/?rest_route=/wp/v2/posts/{site.post_id}")
        assert status == 200, (status, body)
        assert json.loads(body)["title"]["rendered"] == site.post_title
        assert [post["id"] for post in search_posts(origin, site.post_title)] == [site.post_id]
        assert http_get(origin + site.media_path) == (200, site.media_bytes)
        compose_files = list((project / ".wphx/runtime").glob("wphx-*.compose.json"))
        assert [path.name for path in compose_files] == [f"{site.compose_project}.compose.json"]

        # A second wphx dev in the same project must not take over the running site.
        second = DevSession(runtime, project, services=True)
        try:
            second.wait_for(
                "diagnostic",
                predicate=lambda value: value["payload"].get("diagnostic", {}).get("code")
                == "WPHX2333",
                timeout=120,
            )
            second.wait_for("watch-ready", timeout=30)
            assert not [value for value in second.events if value["event"] == "service-ready"]
        finally:
            second.stop(timeout=60)
        assert http_get(origin + site.media_path) == (200, site.media_bytes)
        # Closing the terminal also sends SIGHUP to `docker compose up`, which then ends at once and
        # leaves the containers running: wphx dev must stop them itself.
        session.hang_up(timeout=60)
    finally:
        if session.process.poll() is None:
            session.stop(timeout=60)
    assert not (runtime_directory / f"{site.compose_project}.lock").exists(), "SIGHUP left the site's lock"
    assert_site_kept(site.compose_project, site.volume_names)

    session = DevSession(runtime, project, services=True, fresh=True)
    try:
        ready = wait_for_site(session)
        password = ready["adminLogin"]["password"]
        assert re.fullmatch(r"[0-9a-f]{64}", password) is not None
        assert password != site.password, "--fresh kept the old admin password"
        origin = str(ready["url"]).rstrip("/")
        assert not WordPressAdmin(origin, "wordpresshx_admin", site.password).logged_in
        assert WordPressAdmin(origin, "wordpresshx_admin", password).logged_in
        assert search_posts(origin, site.post_title) == []
        # The plain permalinks of a new site can answer a missing path with a page; the file must be gone.
        assert http_get(origin + site.media_path) != (200, site.media_bytes)
    finally:
        session.stop(timeout=60)
    remove_site(project, site.compose_project)


def run(runtime_root: Path) -> dict[str, object]:
    temporary_parent = Path(os.environ.get("TMPDIR", "/tmp")).resolve()
    with tempfile.TemporaryDirectory(prefix="wordpresshx-sdk045-plugin-", dir=temporary_parent) as raw:
        evidence = Path(raw)
        environment = exact_environment()
        runtime = Runtime(runtime_root, environment)
        first_parent = evidence / "first"
        second_parent = evidence / "second"
        third_parent = evidence / "third"
        dry_parent = evidence / "dry"
        first_parent.mkdir()
        second_parent.mkdir()
        third_parent.mkdir()
        dry_parent.mkdir()

        dry_before = snapshot(dry_parent)
        dry_plan = runtime.scaffold(
            ["new", "plugin", "typed-news", "--project", str(dry_parent), "--dry-run"]
        )
        assert dry_plan["kind"] == "plugin"
        assert dry_plan["operation"] == "new-plugin"
        assert snapshot(dry_parent) == dry_before
        runtime.no_write += 1

        first_plan = runtime.scaffold(
            ["new", "plugin", "typed-news", "--project", str(first_parent)]
        )
        first = first_parent / "typed-news"
        second = second_parent / "typed-news"
        second.mkdir()
        second_plan = runtime.scaffold(["init", "plugin", "--project", str(second)])
        assert second_plan["operation"] == "init-plugin" and second_plan["kind"] == "plugin"
        assert first_plan["files"] == second_plan["files"]
        assert snapshot(first) == snapshot(second)
        maintained_suffixes = {".php", ".js", ".ts", ".tsx", ".css"}
        assert not any(path.suffix in maintained_suffixes for path in first.rglob("*"))
        source_path = first / "src/typed/news/Site.hx"
        source = source_path.read_text()
        assert "WordPress.plugin();" in source
        assert "Plugin Name" not in source and "typed-news" not in source

        before_check = snapshot(first)
        check = runtime.command(first, "check")
        assert any(value.get("stage") == "php-emission" and value.get("status") == "passed" for value in check)
        check_digests = assert_php_quality_event(check)
        assert snapshot(first) == before_check
        runtime.no_write += 1

        before_dry_build = snapshot(first)
        dry_build = runtime.command(first, "build", "--dry-run")
        assert any(value.get("event") == "dry-run-planned" for value in dry_build)
        dry_digests = assert_php_quality_event(dry_build)
        assert snapshot(first) == before_dry_build
        runtime.no_write += 1

        first_build = runtime.command(first, "build")
        second_build = runtime.command(second, "build")
        assert any(value.get("event") == "build-published" for value in first_build)
        assert any(value.get("event") == "build-published" for value in second_build)
        first_digests = assert_php_quality_event(first_build)
        second_digests = assert_php_quality_event(second_build)
        assert output_snapshot(first) == output_snapshot(second)
        # The events name the pinned policy (its digest computed here from the policy files) and the
        # report the build published; check and the dry run gate the same PHP, so they name that report too.
        expected_digests = (
            php_quality_policy_sha256(runtime),
            hashlib.sha256((first / "build/wordpress/.wphx/php-quality.json").read_bytes()).hexdigest(),
        )
        assert [check_digests, dry_digests, first_digests, second_digests] == [expected_digests] * 4, (
            check_digests,
            dry_digests,
            first_digests,
            second_digests,
            expected_digests,
        )
        # The scaffold writes one import.hx for the markup package and one for the editor
        # package, author-owned. A package directory that holds only its import.hx is no
        # package yet: the build has no markup compile, editor script, or markup classes.
        scaffold_paths = {item["path"]: item for item in first_plan["files"]}
        for lane in ("editor", "markup"):
            prelude = scaffold_paths[f"src/typed/news/{lane}/import.hx"]
            assert prelude["ownership"] == "authored", prelude
            assert sorted(path.name for path in (first / f"src/typed/news/{lane}").iterdir()) == ["import.hx"]
        fresh_emission = json.loads((first / "build/wordpress/.wphx/plugin-emission.json").read_text())
        assert fresh_emission["markup"] is None, fresh_emission["markup"]
        assert not (first / "build/wordpress/typed-news/editor").exists()
        # Files that are not Haxe modules, such as a .DS_Store or a README, make no package either.
        stray = [first / "src/typed/news/markup/.DS_Store", first / "src/typed/news/markup/README.md"]
        stray[0].write_bytes(b"\x00\x00\x00\x01Bud1")
        stray[1].write_text("Server HXX for this plugin goes here.\n")
        before_stray = output_snapshot(first)
        runtime.command(first, "check")
        assert output_snapshot(first) == before_stray
        for path in stray:
            path.unlink()

        plugin = first / "build/wordpress/typed-news"
        root_php = plugin / "typed-news.php"
        expected_files = {
            "includes/Bootstrap.php",
            "includes/autoload.php",
            "typed-news.php",
        }
        assert {path.relative_to(plugin).as_posix() for path in plugin.rglob("*.php")} == expected_files
        assert [path.name for path in plugin.rglob("*") if path.is_file() and path.suffix != ".php"] == ["third-party-licenses.txt"]
        # A plugin without any Haxe function has only what wphx itself writes.
        gpl = "GNU GENERAL PUBLIC LICENSE\n                       Version 2, June 1991\n"
        assert_license_file(plugin, "Typed News", {"WordPressHx": ("GPL-2.0-or-later", gpl)})
        assert_public_plugin_permissions(plugin)
        assert_php_quality_report(
            runtime,
            first,
            plugin,
            public_php_files=3,
            private_php_files=0,
            classmap_entries=0,
        )
        root_source = root_php.read_text()
        # Hand-written: the zero-argument declaration's header. `Update URI:
        # false` keeps WordPress.org from offering a directory plugin with the
        # same slug as an update (WordPress 5.8+ Update URI header).
        assert root_source.startswith(
            "<?php\n"
            "/**\n"
            " * Plugin Name: Typed News\n"
            " * Description: Typed News generated by WordPressHx.\n"
            " * Version: 0.0.0\n"
            " * Requires at least: 7.0\n"
            " * Requires PHP: 7.4\n"
            " * Author: WordPressHx project\n"
            " * License: GPL-2.0-or-later\n"
            " * Text Domain: typed-news\n"
            " * Update URI: false\n"
            " */\n"
        ), root_source
        assert "\\Typed\\News\\Bootstrap::boot();" in root_source
        manifest = json.loads((first / "build/wordpress/_GeneratedFiles.json").read_text())
        assert manifest["inputs"]["semanticPlanSha256"] == hashlib.sha256(
            (first / "build/wordpress/.wphx/plugin-plan.json").read_bytes()
        ).hexdigest()
        assert manifest["inputs"]["emissionResultSha256s"] == [
            hashlib.sha256((first / "build/wordpress/.wphx/plugin-emission.json").read_bytes()).hexdigest()
        ]

        before_replay = output_snapshot(first)
        replay = runtime.command(first, "build")
        ownership = next(
            value
            for value in replay
            if value.get("event") == "stage-completed"
            and value.get("stage") == "ownership-publish"
        )
        assert ownership["payload"]["reason"] == "no-op"
        assert output_snapshot(first) == before_replay

        plugin.chmod(0o700)
        (plugin / "includes").chmod(0o700)
        root_php.chmod(0o600)
        mode_repair = runtime.command(first, "build")
        mode_repair_ownership = next(
            value
            for value in mode_repair
            if value.get("event") == "stage-completed"
            and value.get("stage") == "ownership-publish"
        )
        assert mode_repair_ownership["payload"]["reason"] == "no-op"
        assert_public_plugin_permissions(plugin)

        check_plugin_readme(runtime, first)

        custom_source = source.replace(
            "WordPress.plugin();",
            'WordPress.plugin({name: "Typed Dispatch", description: "A concise Haxe plugin.", version: "1.2.3", author: "Acme", '
            'license: "GPL-2.0-or-later", updateUri: "https://updates.example.com/typed-dispatch/"});',
        )
        source_path.write_text(custom_source)
        runtime.command(first, "build")
        custom_php = root_php.read_text()
        assert custom_php.startswith(
            "<?php\n"
            "/**\n"
            " * Plugin Name: Typed Dispatch\n"
            " * Description: A concise Haxe plugin.\n"
            " * Version: 1.2.3\n"
            " * Requires at least: 7.0\n"
            " * Requires PHP: 7.4\n"
            " * Author: Acme\n"
            " * License: GPL-2.0-or-later\n"
            " * Text Domain: typed-news\n"
            " * Update URI: https://updates.example.com/typed-dispatch/\n"
            " */\n"
        ), custom_php

        good_source = source_path.read_text()
        good_outputs = output_snapshot(first)
        # (source, the diagnostic code): a check of the project API with a stable code reports it (PluginErrors).
        invalid_sources = (
            (
                source.replace("WordPress.plugin();", 'WordPress.plugin({unknown: "no"});'),
                "WPHX7007",
            ),
            (
                source.replace("WordPress.plugin();", 'WordPress.plugin({version: "latest"});'),
                "WPHX7018",
            ),
            (
                source.replace(
                    "WordPress.plugin();",
                    "WordPress.plugin({hooks: [Hook.filter(Hooks.theTitle, (title, postId) -> title)]});",
                ),
                # An anonymous callback (PluginErrors.CallbackNotStaticMethod).
                "WPHX7026",
            ),
            (
                source.replace(
                    "\tpublic static final definition = WordPress.plugin();",
                    "\tpublic static final definition = WordPress.plugin({hooks: [Hook.filter(Hooks.theTitle, invalidFilter)]});\n\n"
                    "\tstatic function invalidFilter(title:String, postId:Int):String {\n"
                    "\t\treturn title;\n"
                    "\t}",
                ),
                # A callback that is not public (PluginErrors.CallbackNotPublic).
                "WPHX7027",
            ),
            (
                source.replace(
                    "\tpublic static final definition = WordPress.plugin();",
                    "\tpublic static final definition = WordPress.plugin({hooks: [Hook.filter(Hooks.theTitle, invalidFilter)]});\n\n"
                    "\tpublic static function invalidFilter<T>(title:String, postId:Int):String {\n"
                    "\t\treturn title;\n"
                    "\t}",
                ),
                # A callback with a type parameter (PluginErrors.CallbackTypeParameters).
                "WPHX7030",
            ),
            (
                source.replace(
                    "\tpublic static final definition = WordPress.plugin();",
                    "\tpublic static final definition = WordPress.plugin({hooks: [Hook.filter(Hooks.theTitle, invalidFilter)]});\n\n"
                    "\tpublic static function invalidFilter(title:String):Int {\n"
                    "\t\treturn title.length;\n"
                    "\t}",
                ),
                # A filter callback that returns another type (PluginErrors.FilterResultType).
                "WPHX7118",
            ),
            (
                source.replace(
                    "\tpublic static final definition = WordPress.plugin();",
                    "\tpublic static final definition = WordPress.plugin({hooks: [Hook.filter(Hooks.theTitle, invalidFilter)]});\n\n"
                    "\t@:native(\"renamed\")\n"
                    "\tpublic static function invalidFilter(title:String, postId:Int):String {\n"
                    "\t\treturn title;\n"
                    "\t}",
                ),
                # A callback renamed with @:native (PluginErrors.CallbackModifier).
                "WPHX7028",
            ),
            (
                source.replace(
                    "\tpublic static final definition = WordPress.plugin();",
                    "\tpublic static final definition = WordPress.plugin();\n"
                    "\tpublic static final duplicate = WordPress.plugin();",
                ),
                "WPHX7001",
            ),
        )
        for invalid_source, code in invalid_sources:
            source_path.write_text(invalid_source)
            documents = runtime.command(first, "build", expected=5)
            diagnostic = next(value for value in documents if value.get("event") == "diagnostic")
            assert diagnostic["payload"]["diagnostic"]["code"] == code, (code, diagnostic)
            assert output_snapshot(first) == good_outputs
            runtime.no_write += 1
        source_path.write_text(good_source)

        reject_tampered_plans(runtime, first, source)
        reject_tampered_php_quality_policy(runtime, first)

        dev_cycle(runtime, first, source_path, good_source, root_php)
        assert_public_plugin_permissions(plugin)
        reject_unowned_plugin_entry(runtime, first, plugin)
        try:
            # The default port is taken during the first session, so the site
            # gets another one; the restart must keep it when 8888 is free again.
            with hold_port(8888):
                kept_site = real_wordpress_dev_cycle(
                    runtime,
                    first,
                    source_path,
                    good_source,
                    root_php,
                    plugin,
                )
            assert not kept_site.origin.endswith(":8888"), kept_site.origin
            real_wordpress_site_kept(runtime, first, kept_site)
        finally:
            # A stop keeps the site's volumes; a failed check must not leave them.
            for site_file in (first / ".wphx/runtime").glob("wphx-*.site.json"):
                remove_site(first, site_file.name.removesuffix(".site.json"))

        # The SDK owns the wordpresshx package: a project module there is refused,
        # whether it replaces an API module or a std class that the API modules use
        # without a package name (Haxe resolves an unqualified name in the module's
        # own package first).
        for module, shadow_source in (
            ("wordpresshx/WordPress.hx", "package wordpresshx; final class WordPress {}\n"),
            ("wordpresshx/plan/PluginPlanCodec.hx", "package wordpresshx.plan; final class PluginPlanCodec {}\n"),
            (
                "wordpresshx/plan/Std.hx",
                "package wordpresshx.plan;\n\nclass Std {\n"
                "\tpublic static function string(value:Int):String {\n\t\treturn \"\" + (value == 10 ? 3 : value);\n\t}\n}\n",
            ),
            (
                "wordpresshx/StringTools.hx",
                "package wordpresshx;\n\nclass StringTools {\n"
                "\tpublic static function startsWith(value:String, start:String):Bool {\n\t\treturn true;\n\t}\n}\n",
            ),
        ):
            shadow = first / "src" / module
            shadow.parent.mkdir(parents=True)
            shadow.write_text(shadow_source)
            expect_command_no_write(runtime, first, "build", 5, "WPHX3302")
            shutil.rmtree(first / "src/wordpresshx")
        # Haxe also searches its working directory as a class path, and the
        # typing compile runs in the project root, so a module there, outside
        # every source root, is refused too. This one would replace the Std
        # that wordpresshx.api's PHP code narrows WordPress values with.
        root_shadow = first / "wordpresshx/api/_php/Std.hx"
        root_shadow.parent.mkdir(parents=True)
        root_shadow.write_text(
            "package wordpresshx.api._php;\n\nclass Std {\n"
            "\tpublic static function string(value:Int):String {\n\t\treturn \"5\";\n\t}\n}\n"
        )
        before_root_shadow = snapshot(first)
        documents = runtime.command(first, "build", expected=5)
        diagnostic = next(value for value in documents if value.get("event") == "diagnostic")["payload"]["diagnostic"]
        assert diagnostic["code"] == "WPHX3302" and diagnostic["source"]["path"] == "wordpresshx/api/_php/Std.hx", diagnostic
        assert snapshot(first) == before_root_shadow
        runtime.no_write += 1
        shutil.rmtree(first / "wordpresshx")

        owned_before = root_php.read_bytes()
        root_php.write_bytes(owned_before + b"// modified\n")
        modified_snapshot = snapshot(first)
        documents = runtime.command(first, "build", expected=3)
        diagnostic = next(value for value in documents if value.get("event") == "diagnostic")
        assert diagnostic["payload"]["diagnostic"]["code"] == "WPHX1200"
        assert snapshot(first) == modified_snapshot
        runtime.no_write += 1
        root_php.write_bytes(owned_before)

        php_matrix(plugin, "Typed\\News\\Bootstrap")
        wordpress_result = subprocess.run(
            [
                "bash",
                str(ROOT / "scripts/scaffold/test-plugin-wordpress.sh"),
                str(plugin),
                "typed-news",
                "Typed\\News\\Bootstrap",
                "Typed Dispatch",
                "1.2.3",
            ],
            check=True,
            text=True,
            stdout=subprocess.PIPE,
        )
        wordpress_summary = json.loads(wordpress_result.stdout.splitlines()[-1])
        assert wordpress_summary["outcome"] == "passed"
        private_runtime = exercise_private_runtime(
            runtime,
            first,
            second,
            source,
            third_parent,
        )
        strict_haxe_scan()
        return {
            "schema": "wordpress-hx.sdk045-plugin-scaffold-summary.v1",
            "positiveCases": runtime.positive,
            "negativeCases": runtime.negative,
            "noWriteAssertions": runtime.no_write,
            "generatedFileCount": len(first_plan["files"]),
            "nativePhpFiles": len(expected_files),
            "freshTreeReplay": "byte-identical",
            "buildReplay": "no-op-byte-identical",
            "devReplay": "three-atomic-generations",
            "devWordPress": "inferred-install-activate-reload-cleanup",
            "phpMatrix": ["7.4", "8.4"],
            "privateRuntime": private_runtime,
            "wordpress": "7.0-mariadb-clean-activation",
            "strictHaxe": "passed",
            "outcome": "passed",
        }


def main() -> None:
    if len(sys.argv) != 2:
        raise SystemExit("usage: test-plugin-production.py <compiled-runtime-root>")
    print(json.dumps(run(Path(sys.argv[1])), sort_keys=True, separators=(",", ":")))


if __name__ == "__main__":
    main()
