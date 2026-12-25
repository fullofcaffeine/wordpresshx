#!/usr/bin/env python3
"""Check that `wphx dev` leaves no compile server and no temporary directory behind, however it ends.

Run it after `npm --prefix packages/cli run build`:

    python3 packages/cli/scripts/test-dev-shutdown.py [<wphx executable>]

The default executable is packages/cli/build/wphx.js, run with node. CI runs
this script in the dev-warm lane of the haxe job and in the node-range job.
`--self-test` checks only how case 5 writes its stale lease, against leases
written by hand; scripts/check-repository.sh runs it.

`wphx dev --services=none` starts `haxe --wait` compile servers for its
builds: one for the typing compile, which the lease calls `serverPid`, and one
for each other kind of compile (`requestServers`). What this text says of the
server is checked for each of them. `haxe` on PATH is the Lix shim here, as after `npm install --global
lix`: a Node program that listens on the port and starts the real Haxe server
as its own child, on another port. Stopping only the shim can leave that
child running. `wphx dev` also makes two private directories in the system
temporary directory: one for the server's compiles
(`wordpresshx-compile-server-*`) and one for its watch check
(`wordpresshx-watch-probe-*`). The test gives each session its own temporary
directory (TMPDIR) and finds the server's processes from the lease that
`wphx dev` writes (`.wphx/runtime/compiler-server.json`) and from `ps`.

Expected results, written by hand:

1. A session ended with SIGKILL leaves its server (the shim and the real
   Haxe server) and both directories; that is the precondition. The test then
   stops the killed session's other processes, such as its background PHP
   quality gate, which would otherwise finish their run on their own and
   write into the session's temporary directory meanwhile.
2. The next session in the project stops both of those processes, starts its
   own server, and removes every directory of the killed session
   (`wordpresshx-*`).
3. At that start it also removes these directories, which ended sessions
   left: one whose name records an ended process, a watch check directory
   like it, and one that records no process (as older wphx versions named
   them) and is older than a day. A link inside one of them is removed, not
   followed: the file it points to stays. It keeps: a directory whose name
   records a running process; one that records no process and is new; one
   that others may read (mode 0755); a link with such a name (and the
   directory it points to); and, when `sudo -n` works, one owned by another
   user.
4. Ctrl-C (SIGINT to the session's process group, as a terminal sends it)
   while a build runs a macro that sleeps for 60 s: `wphx dev` reports that
   the typing compile was stopped (WPHX2105), exits 130 within 15 s, and its
   server, its lease and its directories are gone.
5. A lease of an ended session that names a process group which is not that
   session's server: its leader runs with `--wait`, but not with the lease's
   port. The next start leaves that group running and warns (WPHX2100) that
   it could not confirm it.
6. Closing the terminal: that session writes to a pseudo-terminal, the test
   closes it and sends SIGHUP to the session's process group, as a shell
   does to its jobs when its terminal closes. `wphx dev` exits 129, and its
   server, its lease and its directories are gone.
7. Ctrl-C while closing a watch subscription would block for 2 s. On macOS
   libuv's `close` of a directory subscription blocks until fseventsd has
   restarted its FSEvents stream; on a loaded Mac that took up to 2.9 s for
   each of the 17 subscriptions of a new plugin, so a shutdown that closed
   them one by one took minutes at worst, and a test that gave up on it
   killed wphx dev before its compile server was stopped. A Node `--import`
   module makes each `close` called from JavaScript block for 2 s:
   `wphx dev` exits 130 within 15 s, the last event is command-completed,
   and its server, its lease and its directories are gone. This test runs
   outside Windows only, as the whole script does; on Windows `wphx dev`
   still closes each subscription, which is cheap there. It does not cover
   Node's own closing of the handles when a process ends by itself, which on
   macOS costs as much and which `wphx dev` skips by ending with
   `process.exit`; that was measured by hand (0.17 s instead of 7.4 s for 17
   subscriptions).

At the end the test stops every process it started that still runs.
"""

from __future__ import annotations

import json
import os
import pty
import select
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

PACKAGE = SCRIPT_DIRECTORY.parent
SLUG = "shutdown-check"
SOURCE = Path("src/shutdown/check")
SERVER_PREFIX = "wordpresshx-compile-server-"
PROBE_PREFIX = "wordpresshx-watch-probe-"
LEASE = Path(".wphx/runtime/compiler-server.json")
START_TIMEOUT_S = 300.0
# The macro sleeps for SLOW_S; a Ctrl-C must not wait for it.
SLOW_S = 60
INTERRUPT_LIMIT_S = 15.0
EXIT_TIMEOUT_S = 45.0
GONE_TIMEOUT_S = 10.0
# How long the stand-in of case 7 makes each close of a watch subscription block.
CLOSE_MS = 2000
# Older than the day after which a directory named without a process ID counts as stale.
OLD = time.time() - 2 * 86400

SITE = """package shutdown.check;

import wordpresshx.WordPress;

final class Site {
\tpublic static final definition = WordPress.plugin({hooks: [Hook.filter(Hooks.theTitle, Kitchen.label)]});
}
"""

KITCHEN = """package shutdown.check;

final class Kitchen {
\tpublic static function label(title:String):String {
\t\treturn "[" + title + "]";
\t}
}
"""

# A build macro that marks that a compile runs it, then sleeps.
SLOW = """package shutdown.check;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr.Field;

final class Slow {
\tpublic static function build():Array<Field> {
\t\tsys.io.File.saveContent(__MARKER__, "typing");
\t\tSys.sleep(__SLOW__);
\t\treturn Context.getBuildFields();
\t}
}
#end
"""


# Each close of an fs.watch subscription blocks the event loop for __CLOSE_MS__, as libuv's does on macOS until fseventsd
# has restarted its FSEvents stream. NODE_OPTIONS is removed again, so that the processes that wphx dev starts (Haxe
# through the Lix shim, PHP) run unchanged.
SLOW_CLOSE = """import fs from "node:fs";
import { syncBuiltinESMExports } from "node:module";

const pause = new Int32Array(new SharedArrayBuffer(4));
const realWatch = fs.watch;
fs.watch = function (...values) {
  const watcher = realWatch.apply(fs, values);
  const close = watcher.close.bind(watcher);
  watcher.close = () => {
    Atomics.wait(pause, 0, 0, __CLOSE_MS__);
    close();
  };
  return watcher;
};
syncBuiltinESMExports();
delete process.env.NODE_OPTIONS;
"""


def processes() -> dict[int, tuple[int, int, str]]:
    """Every process: its parent, its process group and its command line."""
    listing = subprocess.run(["ps", "-A", "-o", "pid=", "-o", "ppid=", "-o", "pgid=", "-o", "args="], text=True, capture_output=True, check=True)
    result: dict[int, tuple[int, int, str]] = {}
    for line in listing.stdout.splitlines():
        fields = line.split(None, 3)
        if len(fields) >= 3:
            result[int(fields[0])] = (int(fields[1]), int(fields[2]), fields[3] if len(fields) == 4 else "")
    return result


def alive(pid: int) -> bool:
    try:
        os.kill(pid, 0)
    except ProcessLookupError:
        return False
    except PermissionError:
        return True
    # A zombie still answers; ps shows it as <defunct> or with state Z.
    entry = processes().get(pid)
    return entry is not None and "<defunct>" not in entry[2]


def wait_gone(pids: list[int]) -> list[int]:
    deadline = time.monotonic() + GONE_TIMEOUT_S
    while True:
        left = [pid for pid in pids if alive(pid)]
        if not left or time.monotonic() > deadline:
            return left
        time.sleep(0.2)


def ended_pid() -> int:
    """The ID of a process that has ended."""
    process = subprocess.Popen(["true"])
    process.wait()
    return process.pid


def canonical_json(value: object) -> str:
    """JSON as wphx writes its leases (OwnershipJson.encodeDocument): keys sorted, no spaces, one final LF."""
    return json.dumps(value, sort_keys=True, separators=(",", ":"), ensure_ascii=False) + "\n"


def plant_stale_lease(lease_text: str, owner_pid: int, server_pid: int) -> str:
    """`lease_text`, a lease that wphx wrote, with its ownerPid and serverPid replaced.

    wphx reads only a lease in exactly the form it writes, so the lease must come back unchanged from canonical_json;
    otherwise wphx would ignore the planted lease and case 5 would check nothing.
    """
    lease = json.loads(lease_text)
    if canonical_json(lease) != lease_text:
        raise SystemExit(f"could not plant the stale lease: wphx wrote it in another form than this test writes: {lease_text!r}")
    lease["ownerPid"] = owner_pid
    lease["serverPid"] = server_pid
    planted = canonical_json(lease)
    written = json.loads(planted)
    if written["ownerPid"] != owner_pid or written["serverPid"] != server_pid:
        raise SystemExit(f"could not plant the stale lease: {planted!r}")
    return planted


def self_test() -> None:
    """plant_stale_lease against leases written by hand in the form that wphx writes."""
    digest = "1234" + "a" * 60
    root = "b" * 64

    def lease(owner: int, port: int, server: int) -> str:
        return (
            f'{{"compatibilityDigest":"{digest}","ownerPid":{owner},"port":{port},"processOwnership":"owned",'
            f'"projectRootDigest":"{root}","schema":"wordpress-hx.compiler-server-lease.v1","serverPid":{server}}}\n'
        )

    problems = []
    # The decoy's process ID, 1234, also occurs in the port and in the digest.
    planted = plant_stale_lease(lease(4321, 61234, 5555), 777, 1234)
    if planted != lease(777, 61234, 1234):
        problems.append(f"planting serverPid 1234 next to port 61234 wrote {planted!r}")
    # The new owner's process ID is the old server's, and the new server's is part of the old one's.
    planted = plant_stale_lease(lease(4321, 61234, 12345), 12345, 1234)
    if planted != lease(12345, 61234, 1234):
        problems.append(f"planting ownerPid 12345 and serverPid 1234 over serverPid 12345 wrote {planted!r}")
    # A lease in another form is refused: wphx would not read a lease written from it.
    try:
        plant_stale_lease(lease(4321, 61234, 5555).replace('"port":', '"port": '), 777, 1234)
        problems.append("a lease with a space after a colon was planted")
    except SystemExit:
        pass
    if problems:
        raise SystemExit("self-test failed:\n" + "\n".join(problems))
    print("plant_stale_lease self-test passed")


def server(project: Path) -> tuple[int, int]:
    """The shim's process ID, from the lease, and the real Haxe server that it started."""
    lease = json.loads((project / LEASE).read_text(encoding="utf-8"))
    shim = int(lease["serverPid"])
    deadline = time.monotonic() + GONE_TIMEOUT_S
    while True:
        children = [pid for pid, (parent, _, command) in processes().items() if parent == shim and "--wait" in command.split()]
        if len(children) == 1:
            return shim, children[0]
        if time.monotonic() > deadline:
            raise SystemExit(f"expected one real Haxe server started by the shim {shim}, found {children}")
        time.sleep(0.2)


def request_servers(project: Path) -> list[int]:
    """The shims that the lease names under `requestServers`, and the real Haxe servers that they started."""
    shims = [int(entry["serverPid"]) for entry in json.loads((project / LEASE).read_text(encoding="utf-8")).get("requestServers", [])]
    if not shims:
        raise SystemExit("the lease names no server beside the typing compile's: the test would not exercise them")
    return shims + [pid for pid, (parent, _, line) in processes().items() if parent in shims and "--wait" in line.split()]


def directories(temporary: Path) -> list[str]:
    """The temporary directories of wphx in `temporary`."""
    return sorted(path.name for path in temporary.iterdir() if path.name.startswith("wordpresshx-"))


def command(pid: int) -> str | None:
    entry = processes().get(pid)
    return None if entry is None or "<defunct>" in entry[2] else entry[2]


def stop_processes_naming(path: Path, keep: set[int]) -> None:
    """SIGKILL the process groups of the processes whose command line names `path`, except `keep`, and wait until they are gone."""
    found = [pid for pid, (_, _, line) in processes().items() if str(path) in line and pid != os.getpid() and pid not in keep]
    for pid in found:
        try:
            group = os.getpgid(pid)
            if group != os.getpgid(0) and group not in keep:
                os.killpg(group, signal.SIGKILL)
            else:
                os.kill(pid, signal.SIGKILL)
        except (ProcessLookupError, PermissionError):
            pass
    left = wait_gone(found)
    if left:
        raise SystemExit(f"processes naming {path} did not stop: {left}")


def tools(directory: Path) -> Path:
    """`haxe`, `lix` and `haxelib` of the Lix installation on PATH; `haxe` is its shim."""
    real_lix = shutil.which("lix")
    if real_lix is None or not (Path(real_lix).parent / "haxe").exists():
        raise SystemExit("the shutdown check requires lix and its haxe shim on PATH")
    shim = (Path(real_lix).parent / "haxe").resolve()
    if shim.name != "haxeshim.js":
        raise SystemExit(f"the haxe next to lix is not the Lix shim: {shim}")
    directory.mkdir()
    (directory / "haxe").symlink_to(shim)
    (directory / "lix").symlink_to(real_lix)
    haxelib = Path(real_lix).parent / "haxelib"
    if haxelib.exists():
        (directory / "haxelib").symlink_to(haxelib)
    return directory


class TerminalSession:
    """`wphx dev --services=none --json` writing to a pseudo-terminal, in its own process group."""

    def __init__(self, executable: list[str], project: Path, environment: dict[str, str]) -> None:
        self.master, slave = pty.openpty()
        self.process = subprocess.Popen(
            executable + ["dev", "--services=none", "--json"],
            cwd=project,
            env=environment,
            stdin=subprocess.DEVNULL,
            stdout=slave,
            stderr=slave,
            start_new_session=True,
        )
        os.close(slave)
        self.output = b""

    def wait_for(self, event: str) -> None:
        deadline = time.monotonic() + START_TIMEOUT_S
        needle = b'"event":"' + event.encode() + b'"'
        while needle not in self.output:
            remaining = deadline - time.monotonic()
            if remaining <= 0 or self.process.poll() is not None:
                raise SystemExit(f"wphx dev did not report {event}; its output ends with:\n" + self.output[-3000:].decode(errors="replace"))
            ready, _, _ = select.select([self.master], [], [], min(remaining, 1.0))
            if ready:
                try:
                    self.output += os.read(self.master, 65536)
                except OSError:
                    pass

    def hang_up(self) -> int:
        """Close the terminal, then send SIGHUP to the session's process group, as a shell does."""
        os.close(self.master)
        os.killpg(self.process.pid, signal.SIGHUP)
        try:
            return self.process.wait(timeout=EXIT_TIMEOUT_S)
        except subprocess.TimeoutExpired:
            return -999


def main() -> None:
    if sys.argv[1:] == ["--self-test"]:
        self_test()
        return
    argument = sys.argv[1] if len(sys.argv) > 1 else None
    executable = (
        ["node", str(PACKAGE / "build/wphx.js")] if argument is None else [str(Path(argument).resolve()) if os.sep in argument else argument]
    )
    temporary_parent = Path(os.environ.get("TMPDIR", "/tmp")).resolve()
    failures: list[str] = []
    seen: list[int] = []
    sessions: list[subprocess.Popen[str] | subprocess.Popen[bytes]] = []
    decoys: list[subprocess.Popen[bytes]] = []

    def check(name: str, problems: list[str]) -> None:
        if problems:
            failures.append(name + ": " + "; ".join(problems))
            print(f"✗ {name}\n  " + "\n  ".join(problems), flush=True)
        else:
            print(f"✓ {name}", flush=True)

    def serving(project: Path) -> tuple[int, int, list[int]]:
        shim, real = server(project)
        others = request_servers(project)
        seen.extend([shim, real, *others])
        return shim, real, others

    with tempfile.TemporaryDirectory(prefix="wordpresshx-dev-shutdown-", dir=temporary_parent) as directory:
        scratch = Path(directory).resolve()
        session_temporary = scratch / "session-tmp"
        session_temporary.mkdir(mode=0o700)
        environment = dict(os.environ)
        environment["PATH"] = str(tools(scratch / "tools")) + os.pathsep + environment.get("PATH", "")
        for name in ("TMPDIR", "TMP", "TEMP"):
            environment[name] = str(session_temporary)
        (scratch / "dev").mkdir()
        created = subprocess.run(executable + ["new", "plugin", SLUG, "--project", str(scratch / "dev")], text=True, capture_output=True, check=False)
        if created.returncode != 0:
            raise SystemExit("wphx new plugin failed:\n" + created.stdout + created.stderr)
        project = scratch / "dev" / SLUG
        warm.write(project / SOURCE / "Site.hx", SITE)
        warm.write(project / SOURCE / "Kitchen.hx", KITCHEN)
        other_user: Path | None = None
        try:
            # 1. SIGKILL leaves the server and the directories.
            first = warm.Session(executable, project, environment)
            sessions.append(first.process)
            first.wait_for(lambda value: value.get("event") == "watch-ready", 0, START_TIMEOUT_S)
            if not any(value.get("event") == "compiler-server-ready" for value in first.events):
                raise SystemExit("the first session started no compile server: the test would not exercise it")
            old_shim, old_real, old_others = serving(project)
            old_lease = (project / LEASE).read_text(encoding="utf-8")
            os.kill(first.process.pid, signal.SIGKILL)
            first.process.wait()
            problems = []
            if not all(alive(pid) for pid in (old_shim, old_real, *old_others)):
                problems.append(f"after SIGKILL of wphx dev, expected its shim {old_shim}, real server {old_real} and {old_others} to run on")
            # Its other processes name the project or the temporary directory (the shim names the test's tools).
            stop_processes_naming(scratch, {old_shim, old_real, *old_others})
            killed_directories = directories(session_temporary)
            if len([name for name in killed_directories if name.startswith(SERVER_PREFIX)]) != 1 or len(
                [name for name in killed_directories if name.startswith(PROBE_PREFIX)]
            ) != 1:
                problems.append(f"expected one directory of each kind, found {killed_directories}")
            check("a killed session leaves its server and its directories (precondition)", problems)

            # 3. Directories that ended sessions left, and ones that must stay.
            ended = ended_pid()
            precious = scratch / "precious.txt"
            precious.write_text("keep\n", encoding="utf-8")
            link_target = scratch / "link-target"
            link_target.mkdir()
            (link_target / "inside.txt").write_text("keep\n", encoding="utf-8")

            def make(name: str, mode: int = 0o700, modified: float = OLD) -> Path:
                path = session_temporary / name
                path.mkdir()
                (path / "typing").mkdir()
                (path / "typing" / "plan.json").write_text("{}\n", encoding="utf-8")
                (path / "outside").symlink_to(precious)
                path.chmod(mode)
                os.utime(path, (modified, modified))
                return path

            stale = [
                make(f"{SERVER_PREFIX}{ended}-Abc123"),
                make(f"{PROBE_PREFIX}{ended}-Abc123"),
                make(f"{SERVER_PREFIX}Legacy"),
            ]
            kept = {
                "a running owner": make(f"{SERVER_PREFIX}{os.getpid()}-Live12"),
                "no owner, new": make(f"{SERVER_PREFIX}NewOne", modified=time.time()),
                "mode 0755": make(f"{SERVER_PREFIX}{ended}-Open12", mode=0o755),
            }
            link = session_temporary / f"{SERVER_PREFIX}{ended}-Link12"
            link.symlink_to(link_target)
            os.utime(link, (OLD, OLD), follow_symlinks=False)
            if sys.platform != "win32" and subprocess.run(["sudo", "-n", "true"], capture_output=True, check=False).returncode == 0:
                other_user = session_temporary / f"{SERVER_PREFIX}{ended}-Other1"
                for step in (["mkdir", str(other_user)], ["chown", "65534", str(other_user)], ["chmod", "700", str(other_user)], ["touch", "-t", "202001010000", str(other_user)]):
                    subprocess.run(["sudo", "-n", *step], check=True, capture_output=True)
                kept["another user"] = other_user
            else:
                print("- another user's directory: skipped, `sudo -n` is not available", flush=True)

            # 2. The next start stops the killed session's server and removes its directories.
            before = set(directories(session_temporary))
            second = warm.Session(executable, project, environment)
            sessions.append(second.process)
            second.wait_for(lambda value: value.get("event") == "watch-ready", 0, START_TIMEOUT_S)
            new_shim, new_real, new_others = serving(project)
            problems = []
            left = wait_gone([old_shim, old_real, *old_others])
            if left:
                problems.append(f"the killed session's server still runs: {left} (shim {old_shim}, real server {old_real})")
            if new_shim == old_shim or not alive(new_shim):
                problems.append(f"expected a new running server, the lease names {new_shim}")
            remaining = [name for name in killed_directories if (session_temporary / name).exists()]
            if remaining:
                problems.append(f"the killed session's directories remain: {remaining}")
            check("the next start stops the killed session's server and removes its directories", problems)

            problems = [f"not removed: {path.name}" for path in stale if os.path.lexists(path)]
            problems += [f"removed ({reason}): {path.name}" for reason, path in kept.items() if not os.path.lexists(path)]
            if not link.is_symlink() or not (link_target / "inside.txt").exists():
                problems.append("the link or the directory it points to was removed")
            if not precious.exists():
                problems.append("a link inside a removed directory was followed")
            check("a start removes this user's stale directories and keeps the others", problems)

            # 4. Ctrl-C during a long build.
            marker = scratch / "slow-macro-ran"
            warm.write(project / SOURCE / "Slow.hx", SLOW.replace("__MARKER__", json.dumps(str(marker))).replace("__SLOW__", str(SLOW_S)))
            warm.write(project / SOURCE / "Kitchen.hx", KITCHEN.replace("final class Kitchen", "@:build(shutdown.check.Slow.build())\nfinal class Kitchen"))
            deadline = time.monotonic() + START_TIMEOUT_S
            while not marker.exists():
                if time.monotonic() > deadline or second.process.poll() is not None:
                    raise SystemExit("the slow macro never ran; last events:\n" + "\n".join(json.dumps(value) for value in second.events[-10:]))
                time.sleep(0.1)
            session_directories = sorted(set(directories(session_temporary)) - before)
            started = time.monotonic()
            os.killpg(second.process.pid, signal.SIGINT)
            try:
                status: int | None = second.process.wait(timeout=EXIT_TIMEOUT_S)
            except subprocess.TimeoutExpired:
                status = None
            elapsed = time.monotonic() - started
            problems = []
            if status is None:
                problems.append(f"wphx dev had not exited {EXIT_TIMEOUT_S:.0f} s after Ctrl-C")
            elif status != 130:
                problems.append(f"wphx dev exited {status}, expected 130")
            elif elapsed > INTERRUPT_LIMIT_S:
                problems.append(f"wphx dev took {elapsed:.1f} s to exit, more than {INTERRUPT_LIMIT_S:.0f} s")
            # Every event of the interrupted session passes the event contract, and the run ends with its exit status.
            if status is not None:
                second.read_to_end()
            problems.extend(second.invalid)
            if status is not None and not second.invalid:
                try:
                    warm.CONTRACT.validate_cli_run(second.events, warm.EVENT_VALIDATOR, exit_code=status, machine_roots=second.roots)
                except warm.CONTRACT.ContractError as error:
                    problems.append(str(error))
            if not any(
                value.get("event") == "diagnostic" and value.get("payload", {}).get("diagnostic", {}).get("code") == "WPHX2105"
                for value in second.events
            ):
                problems.append("no WPHX2105 diagnostic said that the typing compile was stopped")
            left = wait_gone([new_shim, new_real, *new_others])
            if left:
                problems.append(f"its server still runs: {left}")
            if (project / LEASE).exists():
                problems.append("its lease remains")
            remaining = [name for name in session_directories if (session_temporary / name).exists()]
            if remaining:
                problems.append(f"its directories remain: {remaining}")
            check(f"Ctrl-C during a {SLOW_S} s build exits 130 within {INTERRUPT_LIMIT_S:.0f} s ({elapsed:.1f} s) and leaves nothing", problems)
            if status is None:
                os.killpg(second.process.pid, signal.SIGKILL)
                second.process.wait()

            # 5. A stale lease that names a group which is not its server: the leader runs with --wait, not the lease's port.
            warm.write(project / SOURCE / "Kitchen.hx", KITCHEN)
            (project / SOURCE / "Slow.hx").unlink()
            decoy = subprocess.Popen([sys.executable, "-c", "import time; time.sleep(300)", "--wait", "9"], start_new_session=True)
            decoys.append(decoy)
            if json.loads(old_lease)["port"] == 9:
                raise SystemExit("could not plant the stale lease: its port is the decoy's, 9")
            (project / LEASE).write_text(plant_stale_lease(old_lease, ended_pid(), decoy.pid), encoding="utf-8")

            # 6. Closing the terminal.
            before = set(directories(session_temporary))
            terminal = TerminalSession(executable, project, environment)
            sessions.append(terminal.process)
            terminal.wait_for("watch-ready")
            problems = [] if decoy.poll() is None else [f"the start stopped process group {decoy.pid}, which was not a compile server"]
            if b"WPHX2100" not in terminal.output or f"process group {decoy.pid}".encode() not in terminal.output:
                problems.append(f"no WPHX2100 warning named process group {decoy.pid}")
            check("a stale lease naming another program's --wait process group leaves it running and warns", problems)
            shim, real, others = serving(project)
            session_directories = sorted(set(directories(session_temporary)) - before)
            status = terminal.hang_up()
            problems = [] if status == 129 else [f"wphx dev exited {status}, expected 129"]
            left = wait_gone([shim, real, *others])
            if left:
                problems.append(f"its server still runs: {left}")
            if (project / LEASE).exists():
                problems.append("its lease remains")
            remaining = [name for name in session_directories if (session_temporary / name).exists()]
            if remaining:
                problems.append(f"its directories remain: {remaining}")
            check("closing the terminal (SIGHUP) exits 129 and leaves nothing", problems)

            # 7. Ctrl-C while closing a watch subscription would block, as on a loaded Mac.
            slow_close = scratch / "slow-close.mjs"
            slow_close.write_text(SLOW_CLOSE.replace("__CLOSE_MS__", str(CLOSE_MS)), encoding="utf-8")
            before = set(directories(session_temporary))
            closing = warm.Session(executable, project, {**environment, "NODE_OPTIONS": "--import=" + slow_close.as_uri()})
            sessions.append(closing.process)
            closing.wait_for(lambda value: value.get("event") == "watch-ready", 0, START_TIMEOUT_S)
            shim, real, others = serving(project)
            session_directories = sorted(set(directories(session_temporary)) - before)
            started = time.monotonic()
            os.killpg(closing.process.pid, signal.SIGINT)
            try:
                status = closing.process.wait(timeout=EXIT_TIMEOUT_S)
            except subprocess.TimeoutExpired:
                status = None
            elapsed = time.monotonic() - started
            problems = []
            if status is None:
                problems.append(f"wphx dev had not exited {EXIT_TIMEOUT_S:.0f} s after Ctrl-C")
            elif status != 130:
                problems.append(f"wphx dev exited {status}, expected 130")
            elif elapsed > INTERRUPT_LIMIT_S:
                problems.append(f"wphx dev took {elapsed:.1f} s to exit, more than {INTERRUPT_LIMIT_S:.0f} s")
            if status is not None:
                closing.read_to_end()
                problems.extend(closing.invalid)
                if not closing.invalid:
                    try:
                        warm.CONTRACT.validate_cli_run(closing.events, warm.EVENT_VALIDATOR, exit_code=status, machine_roots=closing.roots)
                    except warm.CONTRACT.ContractError as error:
                        problems.append(str(error))
            left = wait_gone([shim, real, *others])
            if left:
                problems.append(f"its server still runs: {left}")
            if (project / LEASE).exists():
                problems.append("its lease remains")
            remaining = [name for name in session_directories if (session_temporary / name).exists()]
            if remaining:
                problems.append(f"its directories remain: {remaining}")
            check(
                f"Ctrl-C while each close of a watch subscription blocks {CLOSE_MS / 1000:.0f} s exits 130 within "
                f"{INTERRUPT_LIMIT_S:.0f} s ({elapsed:.1f} s) and leaves nothing",
                problems,
            )
            if status is None:
                os.killpg(closing.process.pid, signal.SIGKILL)
                closing.process.wait()
        finally:
            for process in sessions:
                if process.poll() is None:
                    try:
                        os.killpg(process.pid, signal.SIGKILL)
                    except ProcessLookupError:
                        pass
                    process.wait()
            for decoy in decoys:
                if decoy.poll() is None:
                    decoy.kill()
                    decoy.wait()
            # Only a server that still runs: an ended one's process ID may name another program now.
            for pid in seen:
                line = command(pid)
                if line is not None and "--wait" in line.split():
                    try:
                        os.kill(pid, signal.SIGKILL)
                    except (ProcessLookupError, PermissionError):
                        pass
            if other_user is not None:
                subprocess.run(["sudo", "-n", "rm", "-rf", str(other_user)], check=False, capture_output=True)
    if failures:
        raise SystemExit("shutdown checks failed:\n" + "\n".join(failures))
    print("shutdown checks passed")


if __name__ == "__main__":
    main()
