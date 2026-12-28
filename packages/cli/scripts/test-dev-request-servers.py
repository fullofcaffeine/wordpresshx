#!/usr/bin/env python3
"""Check what `wphx dev` publishes when one of its request servers breaks, starts slowly, or gets earlier defines again.

Run it after `npm --prefix packages/cli run build`:

    python3 packages/cli/scripts/test-dev-request-servers.py [<wphx executable>]

The default executable is packages/cli/build/wphx.js, run with node.
CI runs this script in the dev-saves lane of the haxe job.

`wphx dev` has one Haxe compile server for the typing compile and one for each
other kind of compile (RequestServers). The project is the plugin of
test-dev-block-saves.py, which needs four of those: `blocks`, `extensions`,
`private PHP` and `settings`. The lease names each with its process ID.
A Haxe server can answer with status 0 although it compiled nothing, so a
broken server must never pass for a compile. In one session, each save below
must publish what a cold `wphx build` of the same source publishes:

1. For each kind: its server's working directory is removed, after which Haxe
   4.3.7 answers every request with status 0 and no output. wphx dev must warn
   once (`WPHX2104`) and run that compile directly.
2. For each kind: its server is frozen, and killed once it has the request of
   the save. wphx dev must warn once and run that compile directly.
   The save after each of these, which breaks the next kind, must use a new
   server for that kind and the same servers for the others.
3. A second hook is added, which changes the defines of the private PHP
   compile, and removed again. The first save keeps the server; the second
   returns to earlier defines and must start a new one.
4. The private PHP server is killed and its next start takes 5 s. That save
   must compile directly, with one warning (`WPHX2100`); the save after it
   must use the server that has started meanwhile.
5. The private PHP server is killed, its next start takes 60 s, and SIGINT
   reaches only the `wphx dev` process during that start. It ends no step, so
   the build goes on, but it must not publish: `wphx dev` must report
   `WPHX2105` and exit 130.
6. A new session, whose request servers take 60 s to start. Ctrl-C reaches the
   process group while its first build waits for one: the same, within 10 s.
7. A new session. Ctrl-C reaches the process group while WordPress's bundler
   packs the first build's scripts: the same, within 10 s.
"""

from __future__ import annotations

import json
import os
import shutil
import signal
import subprocess
import sys
import tempfile
import time
from importlib import import_module
from pathlib import Path

SCRIPT_DIRECTORY = Path(__file__).resolve().parent
sys.path.insert(0, str(SCRIPT_DIRECTORY))
warm = import_module("test-warm-server")
blocks = import_module("test-dev-block-saves")

PACKAGE = SCRIPT_DIRECTORY.parent
LEASE = Path(".wphx/runtime/compiler-server.json")
KINDS = ("blocks", "extensions", "private PHP", "settings")


def processes() -> list[tuple[int, int, str]]:
    """The process ID, process group and command line of every process that has not ended."""
    listing = subprocess.run(["ps", "-A", "-ww", "-o", "pid=,pgid=,args="], text=True, capture_output=True, check=True).stdout
    rows = [line.split(None, 2) for line in listing.splitlines()]
    return [(int(row[0]), int(row[1]), row[2]) for row in rows if len(row) == 3 and "<defunct>" not in row[2]]


def wait_until(condition, what: str) -> None:
    deadline = time.monotonic() + 120
    while not condition():
        if time.monotonic() > deadline:
            raise SystemExit(f"gave up waiting until {what}")
        time.sleep(0.05)


class RequestServerChecks:
    def __init__(self, checks) -> None:
        self.checks = checks
        self.delay = checks.scratch / "start-delay"
        shim = checks.scratch / "tools/haxeshim.js"
        warm.replace(shim, 'if [ "$1" = --wait ]; then\n', f'if [ "$1" = --wait ]; then\n  [ ! -f "{self.delay}" ] || sleep "$(cat "{self.delay}")"\n')
        self.source = checks.dev / warm.SOURCE
        self.views = self.source / "editor/NoteViews.hx"
        warm.write(self.source / "editor/Note.hx", blocks.NOTE)
        warm.write(self.views, blocks.VIEWS)
        warm.replace(self.source / "Site.hx", "WordPress.plugin({\n", blocks.DECLARED)
        self.message = 0
        self.cold: dict[str, Path] = {}
        self.session = warm.Session(checks.executable, checks.dev, checks.environment)

    def servers(self) -> dict[str, tuple[int, int]]:
        """The process ID and port of each request server that the lease names."""
        lease = json.loads((self.checks.dev / LEASE).read_text(encoding="utf-8"))
        return {entry["kind"]: (entry["serverPid"], entry["port"]) for entry in lease["requestServers"]}

    def edit(self) -> None:
        """Switch a text of the block's view between two values."""
        warm.replace(self.views, f'ariaLabel="Message {self.message}"', f'ariaLabel="Message {1 - self.message}"')
        self.message = 1 - self.message

    def compare(self) -> list[str]:
        """The published plugin against a cold build of the same source, which is made once."""
        key = "\0".join(path.read_text(encoding="utf-8") for path in sorted(self.source.rglob("*.hx")))
        if key not in self.cold:
            built = self.checks.cold_build()
            if built.returncode != 0:
                return [f"the cold wphx build failed: {(built.stdout + built.stderr)[-2000:]}"]
            self.cold[key] = self.checks.scratch / f"kept-{len(self.cold)}"
            shutil.copytree(self.checks.cold, self.cold[key], symlinks=True)
        last, self.checks.cold = self.checks.cold, self.cold[key]
        try:
            return self.checks.compare(False)
        finally:
            self.checks.cold = last

    def save(self, name: str, edit, warnings: tuple[str, ...] = (), replaced: tuple[str, ...] = (), direct: tuple[str, ...] = ()) -> None:
        """One save. `warnings`: the codes of the compile server warnings it must cause. `replaced`: the kinds that must have
        another server than before the save. `direct`: the kinds that must compile without a server."""
        start, calls, before = len(self.session.events), len(self.calls()), self.before
        edit()
        index = self.session.settle(start)
        events = self.session.events[start : index + 1]
        problems = []
        found = [
            value["payload"]["diagnostic"]["code"] + " " + value["payload"]["diagnostic"]["message"]
            for value in events
            if value.get("event") == "diagnostic" and value["payload"]["diagnostic"]["code"] in ("WPHX2100", "WPHX2104")
        ]
        if len(found) != len(warnings) or any(not text.startswith(code) for text, code in zip(found, warnings)):
            problems.append(f"expected the warnings {list(warnings)}, found {found}")
        if any(value.get("event") == "compiler-server-ready" for value in events):
            problems.append("wphx dev replaced the typing compile's server")
        markers = {"blocks": "wordpress_hx_static_block_plan=", "extensions": "wordpress-hx-editor-extensions", "private PHP": "/private-plugin-plan.json", "settings": "/checked-plugin-plan.json"}
        ran = [kind for kind in KINDS if any(markers[kind] in call and "--connect" not in call.split() for call in self.calls()[calls:])]
        if ran != list(direct):
            problems.append(f"expected {list(direct)} to compile directly, found {ran}")
        after = self.servers()
        changed = [kind for kind in KINDS if kind in after and after[kind] != before.get(kind)]
        if changed != list(replaced):
            problems.append(f"expected new servers for {list(replaced)}, found {changed}")
        if self.session.events[index].get("event") != "build-published":
            failed = [value["payload"]["diagnostic"]["message"] for value in events if value.get("status") == "failed" and value.get("event") == "diagnostic"]
            problems.append(f"wphx dev did not publish: {failed}")
        else:
            problems += self.compare()
        self.before = after
        self.checks.check(name, problems)

    def calls(self) -> list[str]:
        return self.checks.calls.read_text(encoding="utf-8").splitlines()

    def freeze_and_kill(self, kind: str) -> None:
        """Save while the server of `kind` is stopped, and kill it once a request of the save waits for its answer."""
        pid, port = self.before[kind]
        members = [member for member, group, _ in processes() if group == pid]
        for member in members:
            os.kill(member, signal.SIGSTOP)
        self.edit()
        wait_until(lambda: any(f"--connect {port} " in line for _, _, line in processes()), f"the {kind} request reached its server")
        # The request is sent at once when its process starts.
        time.sleep(1)
        os.killpg(pid, signal.SIGKILL)

    def kill_and_edit(self, kind: str) -> None:
        """Kill the server of `kind`, and save once wphx dev has seen that it ended: an ended child keeps its process ID until then."""
        pid = self.before[kind][0]
        os.killpg(pid, signal.SIGKILL)

        def gone() -> bool:
            try:
                os.kill(pid, 0)
            except ProcessLookupError:
                return True
            return False

        wait_until(gone, f"wphx dev has seen the end of the {kind} server")
        self.edit()

    def run(self) -> None:
        ready = self.session.wait_for(lambda value: value.get("event") == "watch-ready", 0)
        if not any(value.get("event") == "build-published" for value in self.session.events[:ready]):
            raise SystemExit(f"the first build of wphx dev did not publish: {self.session.events[-10:]}")
        self.before = self.servers()
        if tuple(sorted(self.before)) != KINDS:
            raise SystemExit(f"expected a request server for each of {KINDS}, the lease names {self.before}")

        def empty(kind: str) -> None:
            warm.remove_working_directory(self.before[kind][1], self.checks.scratch, self.checks.dev / ".haxerc")
            self.edit()

        # Each of these saves also checks that the kind of the save before has a new server.
        last: tuple[str, ...] = ()
        for kind in KINDS:
            self.save(f"the {kind} server answers without compiling", lambda: empty(kind), warnings=("WPHX2104",), replaced=last, direct=(kind,))
            last = (kind,)
        for kind in KINDS:
            # Whether the ended connection looks like an answer (WPHX2104) or an error (WPHX2100) is up to the client.
            self.save(f"the {kind} server killed during its request", lambda: self.freeze_and_kill(kind), warnings=("WPHX210",), replaced=last, direct=(kind,))
            last = (kind,)
        self.save("a save after that", self.edit, replaced=last)

        site, kitchen = self.source / "Site.hx", self.source / "Kitchen.hx"
        one_hook, no_method = site.read_text(encoding="utf-8"), kitchen.read_text(encoding="utf-8")
        hook = "Hook.filter(Hooks.theTitle, Kitchen.label)"

        def add_hook() -> None:
            warm.write(kitchen, no_method.replace("\n\tpublic static function label", warm.OPEN_METHOD + "\n\tpublic static function label", 1))
            warm.replace(site, hook, hook + ", " + warm.SECOND_HOOK)

        def remove_hook() -> None:
            warm.write(site, one_hook)
            warm.write(kitchen, no_method)

        self.save("a second hook changes the private PHP defines", add_hook)
        self.save("the second hook removed: earlier defines on a new server", remove_hook, replaced=("private PHP",))

        self.delay.write_text("5\n")
        self.save(
            "the next private PHP server starts slowly",
            lambda: self.kill_and_edit("private PHP"),
            warnings=("WPHX2100",),
            replaced=("private PHP",),
            direct=("private PHP",),
        )
        self.delay.unlink()
        time.sleep(6)
        self.save("the slow server is used once it has started", self.edit)

        self.delay.write_text("60\n")
        # A signal to wphx dev alone stands for a Ctrl-C between two steps: it ends no step, so the build goes on to its publication.
        start = len(self.session.events)
        known = self.before["private PHP"][0]
        self.kill_and_edit("private PHP")
        wait_until(lambda: self.servers().get("private PHP", (known, 0))[0] != known, "the slow server was started")
        self.interrupt("a signal to wphx dev alone stops the build before it publishes", start, os.kill, 60, "the build was stopped by SIGINT")

        # A terminal's Ctrl-C reaches the process group, so it ends the running step: here the wait for the server, in a first build.
        # The delay begins once the server of the typing compile runs: without that one, a session starts no others.
        self.delay.unlink()
        self.session = warm.Session(self.checks.executable, self.checks.dev, self.checks.environment)
        self.session.wait_for(lambda value: value.get("event") == "compiler-server-ready", 0)
        self.delay.write_text("60\n")
        wait_until(lambda: self.lease_of(self.session.process.pid), "the first build started a request server")
        self.interrupt("Ctrl-C while a request server starts stops the build", 0, os.killpg, 10, "the start of a compile server was stopped by SIGINT")

        self.delay.unlink()
        self.session = warm.Session(self.checks.executable, self.checks.dev, self.checks.environment)
        group = self.session.process.pid
        wait_until(lambda: any(row[1] == group and "wp-scripts" in row[2] for row in processes()), "the first build started WordPress's bundler")
        self.interrupt("Ctrl-C while WordPress's bundler runs stops the build", 0, os.killpg, 10, "WordPress's bundler was stopped by SIGINT")

    def lease_of(self, pid: int) -> bool:
        """Whether the lease is of this session, and names a request server."""
        try:
            lease = json.loads((self.checks.dev / LEASE).read_text(encoding="utf-8"))
        except (FileNotFoundError, json.JSONDecodeError):
            return False
        return lease["ownerPid"] == pid and bool(lease.get("requestServers"))

    def interrupt(self, name: str, start: int, send, limit: float, message: str) -> None:
        """Send SIGINT during the build whose events begin at `start`: it must say `message`, publish nothing and exit 130 within `limit` seconds."""
        time.sleep(0.5)
        began = time.monotonic()
        send(self.session.process.pid, signal.SIGINT)
        try:
            status: int | None = self.session.process.wait(timeout=90)
        except subprocess.TimeoutExpired:
            status = None
        elapsed = time.monotonic() - began
        self.session.read_to_end()
        events = self.session.events[start:]
        problems = [] if status == 130 and elapsed < limit else [f"wphx dev exited {status} after {elapsed:.1f} s, expected 130 within {limit} s"]
        if any(value.get("event") == "build-published" for value in events):
            problems.append("wphx dev published after the signal")
        stopped = [value["payload"]["diagnostic"] for value in events if value.get("event") == "diagnostic"]
        stopped = [found["message"] for found in stopped if found["code"] == "WPHX2105"]
        if len(stopped) != 1 or not stopped[0].startswith(message):
            problems.append(f"expected one WPHX2105 diagnostic that starts with {message!r}, found {stopped}")
        self.checks.check(name, problems)


def main() -> None:
    argument = sys.argv[1] if len(sys.argv) > 1 else None
    executable = (
        ["node", str(PACKAGE / "build/wphx.js")] if argument is None else [str(Path(argument).resolve()) if os.sep in argument else argument]
    )
    temporary_parent = Path(os.environ.get("TMPDIR", "/tmp")).resolve()
    with tempfile.TemporaryDirectory(prefix="wordpresshx-dev-requests-", dir=temporary_parent) as directory:
        checks = warm.Checks(executable, Path(directory).resolve())
        servers = RequestServerChecks(checks)
        try:
            servers.run()
        finally:
            groups = [pid for pid, _ in servers.before.values()] if hasattr(servers, "before") else []
            servers.session.stop()
            warm.reap_compile_servers(groups, 0)
    if checks.failures:
        raise SystemExit("request server checks failed:\n" + "\n".join(checks.failures))
    print("request server checks passed")


if __name__ == "__main__":
    main()
