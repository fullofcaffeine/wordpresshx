#!/usr/bin/env python3
"""Check which `haxe` sends the compile-server requests of `wphx dev`.

Run it after `npm --prefix packages/cli run build`:

    python3 packages/cli/scripts/test-haxe-client.py [<wphx executable>]

The default executable is packages/cli/build/wphx.js, run with node.
CI runs this script in the editor-dev lane of the haxe job and in the
node-range job. At the end it runs test-dev-watch-start.py.

The Lix `haxe` shim is a Node program: starting it costs about 0.3 s on a busy
machine, against about 0.03 s for the Haxe binary it runs. When the first
`haxe` on PATH is the Lix shim (a link to Lix's `haxeshim.js`), `wphx dev`
finds that binary the way the shim does (the `.haxerc` version below the Lix
root) and sends its typing, settings-check and private PHP requests with it.
The test puts on PATH a `haxe` that records every call. In cases 1 and 2 it
links to a `haxeshim.js` of its own, which then runs the real Lix shim (case
1) or the real Haxe binary (case 2). Each case makes a plugin with a hook
callback with `wphx new plugin` and runs `wphx dev --services=none`:

1. The shim's binary is found. A whitespace save sends no `--connect`
   request through PATH, and publishes what a cold `wphx build` publishes.
   Then `.haxerc` names an installation that does not exist: the compile
   server restarts and wphx dev warns once that it cannot use the binary
   (WPHX2100). The build fails too, but because `.haxerc` no longer holds the
   content the project pins for it, not because of the missing binary. When
   `.haxerc` is restored, wphx dev starts a new server, finds the binary
   again, and the next save again sends no request through PATH and matches a
   cold build.
2. The binary cannot be found: `HAXESHIM_ROOT` names an empty directory,
   which this case's shim ignores. wphx dev warns once (WPHX2100), sends its
   requests with `haxe` from PATH, and the save still publishes.
3. `haxe` is a script that starts the real shim with node, as pnpm installs
   it, not a link. wphx dev prints one information line (WPHX2103, severity
   info) that says why it cannot use the binary, sends its requests with
   `haxe` from PATH, and the save publishes.

The script prints how long each save took.
"""

from __future__ import annotations

import json
import os
import shlex
import shutil
import subprocess
import sys
import tempfile
import time
from importlib import import_module
from pathlib import Path

SCRIPT_DIRECTORY = Path(__file__).resolve().parent
sys.path.insert(0, str(SCRIPT_DIRECTORY))
warm = import_module("test-warm-server")

PACKAGE = SCRIPT_DIRECTORY.parent
SLUG = "client-check"
SOURCE = Path("src/client/check")
PLUGIN = Path("build/wordpress") / SLUG
MISSING_HAXERC = '{\n  "version": "./missing-haxe",\n  "resolveLibs": "scoped"\n}\n'

SITE = """package client.check;

import wordpresshx.WordPress;

final class Site {
\tpublic static final definition = WordPress.plugin({hooks: [Hook.filter(Hooks.theTitle, Kitchen.label)]});
}
"""

KITCHEN = """package client.check;

// note 0
final class Kitchen {
\tpublic static function label(title:String):String {
\t\treturn "[" + title + "]";
\t}
}
"""


def real_binary(haxerc: Path) -> Path:
    """The Haxe binary of `haxerc`'s version below the Lix root, for the fixture of case 2."""
    root = os.environ.get("HAXE_ROOT") or os.environ.get("HAXESHIM_ROOT") or str(Path.home() / "haxe")
    version = json.loads(haxerc.read_text())["version"]
    binary = Path(root) / "versions" / version / ("haxe.exe" if os.name == "nt" else "haxe")
    if not binary.is_file():
        raise SystemExit(f"the Haxe client check needs the Lix installation of Haxe {version}")
    return binary


def tools(directory: Path, log: Path, target: Path, wrapped: bool = False) -> Path:
    """`haxe` on PATH: a link to a `haxeshim.js` that records each call in `log` and runs `target`.
    `wrapped`: instead a script named `haxe` that records each call and runs `target`, the real
    `haxeshim.js`, with node, as pnpm installs the shim."""
    real_lix = shutil.which("lix")
    if real_lix is None or not (Path(real_lix).parent / "haxe").exists():
        raise SystemExit("the Haxe client check requires lix and its haxe shim on PATH")
    directory.mkdir()
    record = f'#!/bin/sh\nprintf \'%s\\n\' "$*" >>{shlex.quote(str(log))}\n'
    if wrapped:
        node = shutil.which("node")
        if node is None:
            raise SystemExit("the Haxe client check requires node on PATH")
        script = directory / "haxe"
        script.write_text(record + f'exec {shlex.quote(node)} {shlex.quote(str(target))} "$@"\n')
        script.chmod(0o755)
    else:
        shim = directory / "haxeshim.js"
        shim.write_text(record + f'exec {shlex.quote(str(target))} "$@"\n')
        shim.chmod(0o755)
        (directory / "haxe").symlink_to(shim)
    (directory / "lix").symlink_to(real_lix)
    haxelib = Path(real_lix).parent / "haxelib"
    if haxelib.exists():
        (directory / "haxelib").symlink_to(haxelib)
    return directory


class Case:
    def __init__(self, executable: list[str], scratch: Path, target: Path, environment: dict[str, str], wrapped: bool = False) -> None:
        self.executable = executable
        self.log = scratch / "path-haxe.log"
        self.log.touch()
        self.environment = {
            **environment,
            "PATH": str(tools(scratch / "tools", self.log, target, wrapped)) + os.pathsep + environment.get("PATH", ""),
        }
        (scratch / "dev").mkdir()
        created = subprocess.run(
            executable + ["new", "plugin", SLUG, "--project", str(scratch / "dev")],
            env=self.environment,
            text=True,
            capture_output=True,
            check=False,
        )
        if created.returncode != 0:
            raise SystemExit("wphx new plugin failed:\n" + created.stdout + created.stderr)
        self.dev = scratch / "dev" / SLUG
        warm.write(self.dev / SOURCE / "Site.hx", SITE)
        warm.write(self.dev / SOURCE / "Kitchen.hx", KITCHEN)
        self.cold = scratch / "cold" / SLUG
        shutil.copytree(self.dev, self.cold, symlinks=True)
        self.notes = 0

    def calls(self) -> list[str]:
        return self.log.read_text().splitlines()

    def warnings(self, session: warm.Session, after: int) -> list[str]:
        return [
            str(value["payload"]["diagnostic"].get("message", ""))
            for value in session.events[after:]
            if value.get("event") == "diagnostic" and value["payload"].get("diagnostic", {}).get("code") == "WPHX2100"
        ]

    def information(self, session: warm.Session) -> list[dict[str, object]]:
        """The information lines (WPHX2103) of the session."""
        return [
            value["payload"]["diagnostic"]
            for value in session.events
            if value.get("event") == "diagnostic" and value["payload"].get("diagnostic", {}).get("code") == "WPHX2103"
        ]

    def cold_matches(self) -> list[str]:
        shutil.rmtree(self.cold / "src")
        shutil.copytree(self.dev / "src", self.cold / "src")
        cold = subprocess.run(
            self.executable + ["build"], cwd=self.cold, env=self.environment, text=True, capture_output=True, check=False, timeout=900
        )
        if cold.returncode != 0:
            return [f"the cold wphx build exited {cold.returncode}: {cold.stderr.strip()[:1500]}"]
        tree = subprocess.run(["diff", "-r", str(self.dev / PLUGIN), str(self.cold / PLUGIN)], text=True, capture_output=True, check=False)
        return [] if tree.returncode == 0 else ["diff -r of the plugin folders:\n" + tree.stdout[:2000]]

    def save(self, session: warm.Session) -> tuple[dict[str, object], list[str], float]:
        """A save that adds or removes a space after the code of a line: wphx dev compiles it (a change of a line comment's
        text alone would compile nothing), and the plugin stays the same bytes. Returns its outcome, the calls of `haxe`
        on PATH during it, and its time."""
        self.notes += 1
        calls_before = len(self.calls())
        before = len(session.events)
        started = time.monotonic()
        old, new = ("final class Kitchen {\n", "final class Kitchen { \n") if self.notes % 2 == 1 else ("final class Kitchen { \n", "final class Kitchen {\n")
        warm.replace(self.dev / SOURCE / "Kitchen.hx", old, new)
        index = session.settle(before)
        return session.events[index], self.calls()[calls_before:], session.arrivals[index] - started


def check(failures: list[str], name: str, problems: list[str]) -> None:
    if problems:
        failures.append(name + ": " + "; ".join(problems))
        print(f"✗ {name}\n  " + "\n  ".join(problems), flush=True)
    else:
        print(f"✓ {name}", flush=True)


def no_requests_through_path(outcome: dict[str, object], calls: list[str]) -> list[str]:
    problems = [] if outcome.get("event") == "build-published" else ["the save did not publish"]
    connected = [call for call in calls if "--connect" in call.split()]
    if connected:
        problems.append(f"{len(connected)} compile-server requests went through `haxe` on PATH")
    return problems


def found_case(executable: list[str], scratch: Path, failures: list[str]) -> None:
    lix_haxe = Path(shutil.which("lix") or "lix").parent / "haxe"
    case = Case(executable, scratch, lix_haxe, dict(os.environ))
    session = warm.Session(executable, case.dev, case.environment)
    try:
        ready = session.wait_for(lambda value: value.get("event") == "watch-ready", 0)
        problems = []
        if not any(value.get("event") == "compiler-server-ready" for value in session.events[: ready + 1]):
            problems.append("wphx dev did not start its compile server")
        if case.warnings(session, 0):
            problems.append(f"unexpected warnings: {case.warnings(session, 0)}")
        check(failures, "the Lix shim's binary: wphx dev starts without a warning", problems)

        outcome, calls, seconds = case.save(session)
        print(f"  whitespace save: {outcome.get('event')} after {seconds:.2f} s; `haxe` on PATH ran {calls}", flush=True)
        check(failures, "a whitespace save sends no request through the Lix shim", no_requests_through_path(outcome, calls))
        check(failures, "that save matches a cold wphx build", case.cold_matches())

        haxerc = case.dev / ".haxerc"
        original = haxerc.read_bytes()
        before = len(session.events)
        haxerc.write_text(MISSING_HAXERC)
        index = session.settle(before)
        problems = [] if session.events[index].get("event") == "build-retained" else ["a .haxerc without an installation still published"]
        if not any("names" in message for message in case.warnings(session, before)):
            problems.append(f"no warning about the installation .haxerc names: {case.warnings(session, before)}")
        check(failures, "a .haxerc naming a missing installation is found again, warns, and fails the build", problems)

        before = len(session.events)
        haxerc.write_bytes(original)
        index = session.settle(before)
        problems = [] if session.events[index].get("event") == "build-published" else ["the build after restoring .haxerc did not publish"]
        if not any(value.get("event") == "compiler-server-ready" for value in session.events[before:]):
            problems.append("wphx dev started no new compile server after .haxerc was restored")
        check(failures, "restoring .haxerc starts a new compile server", problems)

        outcome, calls, seconds = case.save(session)
        print(f"  whitespace save after the restart: {outcome.get('event')} after {seconds:.2f} s; `haxe` on PATH ran {calls}", flush=True)
        check(failures, "after the restart, a save again sends no request through the Lix shim", no_requests_through_path(outcome, calls))
        check(failures, "that save matches a cold wphx build", case.cold_matches())
    finally:
        status = session.stop()
        check(failures, "Ctrl-C stops wphx dev", [] if status == 130 else [f"wphx dev exited {status}"])


def not_found_case(executable: list[str], scratch: Path, failures: list[str], haxerc: Path) -> None:
    empty = scratch / "empty-lix-root"
    empty.mkdir()
    environment = {key: value for key, value in os.environ.items() if key != "HAXE_ROOT"}
    environment["HAXESHIM_ROOT"] = str(empty)
    case = Case(executable, scratch, real_binary(haxerc), environment)
    session = warm.Session(executable, case.dev, case.environment)
    try:
        session.wait_for(lambda value: value.get("event") == "watch-ready", 0)
        warnings = case.warnings(session, 0)
        problems = []
        if len(warnings) != 1 or "PATH" not in warnings[0]:
            problems.append(f"expected one warning about running `haxe` from PATH, found {warnings}")
        check(failures, "a missing Lix binary: wphx dev warns once", problems)

        outcome, calls, seconds = case.save(session)
        print(f"  whitespace save: {outcome.get('event')} after {seconds:.2f} s; `haxe` on PATH ran {calls}", flush=True)
        problems = [] if outcome.get("event") == "build-published" else ["the save did not publish"]
        if not any("--connect" in call.split() for call in calls):
            problems.append("no compile-server request went through `haxe` on PATH")
        if len(case.warnings(session, 0)) != 1:
            problems.append("the warning was repeated")
        check(failures, "the save sends its requests with `haxe` from PATH and publishes", problems)
    finally:
        status = session.stop()
        check(failures, "Ctrl-C stops wphx dev", [] if status == 130 else [f"wphx dev exited {status}"])


def wrapped_case(executable: list[str], scratch: Path, failures: list[str]) -> None:
    shim = Path(os.path.realpath(Path(shutil.which("lix") or "lix").parent / "haxe"))
    case = Case(executable, scratch, shim, dict(os.environ), wrapped=True)
    session = warm.Session(executable, case.dev, case.environment)
    try:
        session.wait_for(lambda value: value.get("event") == "watch-ready", 0)
        lines = case.information(session)
        problems = []
        if len(lines) != 1 or lines[0].get("severity") != "info" or "script" not in str(lines[0].get("message", "")):
            problems.append(f"expected one information line about the script, found {lines}")
        if case.warnings(session, 0):
            problems.append(f"unexpected warnings: {case.warnings(session, 0)}")
        check(failures, "a script that starts the Lix shim: wphx dev says once why it cannot use the binary", problems)

        outcome, calls, seconds = case.save(session)
        print(f"  whitespace save: {outcome.get('event')} after {seconds:.2f} s; `haxe` on PATH ran {calls}", flush=True)
        problems = [] if outcome.get("event") == "build-published" else ["the save did not publish"]
        if not any("--connect" in call.split() for call in calls):
            problems.append("no compile-server request went through `haxe` on PATH")
        if len(case.information(session)) != 1:
            problems.append("the information line was repeated")
        check(failures, "the save sends its requests with that script and publishes", problems)
    finally:
        status = session.stop()
        check(failures, "Ctrl-C stops wphx dev", [] if status == 130 else [f"wphx dev exited {status}"])


def main() -> None:
    executable = [sys.argv[1]] if len(sys.argv) > 1 else ["node", str(PACKAGE / "build/wphx.js")]
    temporary_parent = Path(os.environ.get("TMPDIR", "/tmp")).resolve()
    failures: list[str] = []
    with tempfile.TemporaryDirectory(prefix="wordpresshx-haxe-client-", dir=temporary_parent) as directory:
        root = Path(directory).resolve()
        (root / "found").mkdir()
        found_case(executable, root / "found", failures)
        (root / "not-found").mkdir()
        not_found_case(executable, root / "not-found", failures, root / "found/dev" / SLUG / ".haxerc")
        (root / "wrapped").mkdir()
        wrapped_case(executable, root / "wrapped", failures)
    # CI runs the watch start check through this script, in the same lanes; it runs whatever the checks above found.
    watch_start = subprocess.run([sys.executable, str(SCRIPT_DIRECTORY / "test-dev-watch-start.py"), *sys.argv[1:2]], check=False)
    if failures:
        raise SystemExit("Haxe client checks failed:\n" + "\n".join(failures))
    print("Haxe client checks passed")
    if watch_start.returncode != 0:
        raise SystemExit("watch start checks failed (test-dev-watch-start.py, above)")


if __name__ == "__main__":
    main()
