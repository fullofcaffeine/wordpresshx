#!/usr/bin/env python3
"""Check that `wphx dev` builds through a warm Haxe compile server exactly what a cold `wphx build` builds.

Run it after `npm --prefix packages/cli run build`:

    python3 packages/cli/scripts/test-warm-server.py [<wphx executable>]

The default executable is packages/cli/build/wphx.js, run with node.
`scripts/examples/test-quick-start.sh` runs this script with the wphx it
builds and links.

`wphx dev --services=none` types the plugin, checks its settings and compiles
its private PHP through one `haxe --wait` server for the whole session. Haxe
reuses the typed module of a file whose time, in whole seconds, has not
changed, and does not run that module's macros again, so a cached module must
never change what a build writes. The test makes one plugin with `wphx new
plugin` (a hook callback, a REST route and a settings page), starts `wphx dev`,
and edits it step by step. After each step it copies the source into a second
project and runs a cold `wphx build` there (no server). The published plugin
folders and ZIPs of both must be the same bytes (`diff -r`, `cmp`). A step
whose source does not compile must fail in both with the same messages, and
`wphx dev` must keep its last plugin; every other step must publish.

The steps, in order:

1. an asset is added, so no Haxe file changes. A server that reused the entry
   point's typed module would not run `WordPress.plugin`, would write no plugin
   plan, and wphx would publish the project as one without a plugin;
2. a comment in the callback module; 3. a module the entry point does not
   import; 4. a code change in the callback;
5. another code change in the callback, after which the test sets the file's
   modification time back to the one it had: an edit within the same second.
   A server that reused that module would compile the old code;
6. a second hook; 7. that hook removed again;
8. a markup package with a server HXX hook callback;
9. an asset again. A server that reused the markup class would find it extern,
   which the boundary check made it after the earlier typing, and would refuse
   it as a hook callback;
10. an error in the markup function's body, which only the reflaxe.php compile
    types, then 11. its fix. The build of step 10 stops after a passing typing
    request (the test checks that it is the only request), so the typing
    request of step 11 is the next request in the same cache. A server that
    kept the macro statics of the previous request fails there with "A project
    may declare exactly one WordPress plugin". (When the settings check and the
    private PHP compile run in between, as in every passing build, Haxe gives
    the macro classes new static storage.)
12. the callback class renamed (file, class and its uses in the entry point);
13. a type error, then 14. its fix;
15. the compile server is stopped, then a comment: `wphx dev` starts a new
    server in a new private directory. In every other step it must keep its
    server; a new one would start with an empty cache and hide what the step
    checks.

The test also reads the server's own log (it starts the server through a
`haxe` on PATH that adds `-v`). Every request must reuse cached modules and
type again only the project's own modules (and the private entry that imports
them), except a request whose defines changed in that step, which starts a new
cache: the private PHP compile when the planned callbacks change, all three
when the markup package appears, and all after the server is stopped. In the
two asset steps the typing request must type again exactly the project's
modules. After Ctrl-C, no private directory of either server may remain. The
script prints, for each step, how long `wphx dev` took and how many classes
each server request typed.
"""

from __future__ import annotations

import json
import os
import re
import shlex
import shutil
import signal
import subprocess
import sys
import tempfile
import threading
import time
from pathlib import Path

PACKAGE = Path(__file__).resolve().parents[1]
SLUG = "warm-check"
SOURCE = Path("src/warm/check")
PLUGIN = Path("build/wordpress") / SLUG
ZIP = Path("dist") / f"{SLUG}.zip"

SITE = """package warm.check;

import wordpresshx.WordPress;

/** A plugin that a warm compile server must build exactly as a cold build does. */
final class Site {
\tpublic static final definition = WordPress.plugin({
\t\thooks: [Hook.filter(Hooks.theTitle, Kitchen.label)],
\t\troutes: [Rest.get("/count/{items}", Public, Kitchen.count)],
\t\tsettings: [SettingsPage.of(Shelf)]
\t});
}
"""

KITCHEN = """package warm.check;

/** The answer of the public count route. */
typedef Count = {
\tfinal items:Int;
}

// note 0
final class Kitchen {
\tpublic static function label(title:String):String {
\t\treturn "[" + title + "]";
\t}

\tpublic static function count(items:Int):Count {
\t\treturn {items: items};
\t}
}
"""

SHELF = """package warm.check;

/** Settings > Warm Check: one WordPress option. */
@:structInit final class Shelf {
\t@:label("Shelf label") public final label = "Fresh";
}
"""

NOTES = """package warm.check;

/** A module that the entry point does not import. */
final class Notes {
\tpublic static function count():Int {
\t\treturn 1;
\t}
}
"""

BADGE = """package warm.check.markup;

import wordpress.hx.hxx.ServerMarkup;

/** A markup package callback; wphx compiles it through reflaxe.php, not through the compile server. */
final class Badge {
\tpublic static function decorate(title:String):ServerMarkup {
\t\treturn <span class="warm-badge">{title}</span>;
\t}
}
"""

SECOND_HOOK = "Hook.action(Hooks.init, Kitchen.open)"
OPEN_METHOD = "\n\tpublic static function open():Void {}\n"
MARKUP_HOOK = "Hook.filter(Hooks.theTitle, Badge.decorate, Priority.of(20))"
MARKUP_RETURN = 'return <span class="warm-badge">{title}</span>;'
REQUEST_KINDS = ("typing", "settings check", "private PHP")
# A module outside the project that the private PHP compile types again when a callback it calls changes.
PRIVATE_ENTRY = "wordpresshx.privateentry.Entry"


class Session:
    """`wphx dev --services=none --json`, with its event stream read in the background."""

    def __init__(self, executable: list[str], project: Path, environment: dict[str, str]) -> None:
        self.events: list[dict[str, object]] = []
        # When each event arrived (time.monotonic()), by index.
        self.arrivals: list[float] = []
        self.errors: list[str] = []
        self.condition = threading.Condition()
        self.process = subprocess.Popen(
            executable + ["dev", "--services=none", "--json"],
            cwd=project,
            env=environment,
            text=True,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            start_new_session=True,
        )
        threading.Thread(target=self._read, daemon=True).start()
        threading.Thread(target=self._read_errors, daemon=True).start()

    def _read(self) -> None:
        assert self.process.stdout is not None
        for line in self.process.stdout:
            try:
                value = json.loads(line)
            except json.JSONDecodeError:
                value = {"event": "unparsed", "text": line}
            with self.condition:
                self.events.append(value)
                self.arrivals.append(time.monotonic())
                self.condition.notify_all()

    def _read_errors(self) -> None:
        assert self.process.stderr is not None
        for line in self.process.stderr:
            self.errors.append(line)

    def wait_for(self, predicate, after: int, timeout: float = 600.0) -> int:
        deadline = time.monotonic() + timeout
        with self.condition:
            while True:
                for index in range(after, len(self.events)):
                    if predicate(self.events[index]):
                        return index
                remaining = deadline - time.monotonic()
                if remaining <= 0 or self.process.poll() is not None:
                    raise SystemExit(
                        "wphx dev did not report the expected event; last events:\n"
                        + "\n".join(json.dumps(value) for value in self.events[-15:])
                        + "\nstderr:\n"
                        + "".join(self.errors[-20:])
                    )
                self.condition.wait(min(remaining, 1.0))

    def settle(self, after: int) -> int:
        """Wait for the outcome of every rebuild that edits since `after` scheduled; return the index of the last outcome."""
        outcome = self.wait_for(lambda value: value.get("event") in ("build-published", "build-retained"), after)
        while True:
            # A rebuild that starts after this one ends (an edit seen late) has its own outcome.
            time.sleep(1.5)
            with self.condition:
                later = [
                    index
                    for index in range(outcome + 1, len(self.events))
                    if self.events[index].get("event") in ("rebuild-scheduled", "change-detected")
                ]
            if not later:
                return outcome
            outcome = self.wait_for(lambda value: value.get("event") in ("build-published", "build-retained"), later[0])

    def stop(self) -> int:
        if self.process.poll() is None:
            os.killpg(self.process.pid, signal.SIGINT)
        try:
            return self.process.wait(timeout=60)
        except subprocess.TimeoutExpired:
            os.killpg(self.process.pid, signal.SIGKILL)
            return self.process.wait()


def write(path: Path, text: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8")


def replace(path: Path, old: str, new: str) -> None:
    text = path.read_text(encoding="utf-8")
    if text.count(old) != 1:
        raise SystemExit(f"edit anchor {old!r} is not in {path} exactly once")
    path.write_text(text.replace(old, new), encoding="utf-8")


def tools(directory: Path, log: Path) -> Path:
    """A `haxe` that starts the compile server with -v, writing its log to `log`, next to the real `lix` and `haxelib`."""
    real_lix = shutil.which("lix")
    if real_lix is None or not (Path(real_lix).parent / "haxe").exists():
        raise SystemExit("the warm server check requires lix and its haxe shim on PATH")
    # wphx uses the haxe next to the first lix on PATH for its Lix-scoped compiles.
    haxe = Path(real_lix).parent / "haxe"
    haxelib = Path(real_lix).parent / "haxelib"
    directory.mkdir()
    wrapper = directory / "haxe"
    wrapper.write_text(
        "#!/bin/sh\n"
        'if [ "$1" = --wait ]; then\n'
        f'  exec {shlex.quote(str(haxe))} -v "$@" >>{shlex.quote(str(log))} 2>&1\n'
        "fi\n"
        f'exec {shlex.quote(str(haxe))} "$@"\n'
    )
    wrapper.chmod(0o755)
    (directory / "lix").symlink_to(real_lix)
    if haxelib.exists():
        (directory / "haxelib").symlink_to(haxelib)
    return directory


def requests(log: Path, start: int) -> list[dict[str, object]]:
    """The server requests logged after line `start`: which compile, the cached modules it typed again, and how many classes it typed."""
    lines = log.read_text(encoding="utf-8", errors="replace").splitlines()[start:]
    found: list[dict[str, object]] = []
    current: dict[str, object] | None = None
    for line in lines:
        if line.startswith("Processing Arguments ["):
            arguments = line
            kind = (
                "typing" if "/typing/plugin-plan.json" in arguments
                else "settings check" if "/settings/checked-plugin-plan.json" in arguments
                else "private PHP" if "/private/private-plugin-plan.json" in arguments
                else "other"
            )
            current = {"kind": kind, "retyped": [], "reused": 0, "classes": None}
            found.append(current)
        elif current is not None:
            skipped = re.search(r"skipping (\S+) \(", line)
            if skipped:
                current["retyped"].append(skipped.group(1))
            elif re.search(r"reusing \S+", line):
                current["reused"] = int(current["reused"]) + 1
            stats = re.match(r"Stats = \d+ files, (\d+) classes", line)
            if stats:
                current["classes"] = int(stats.group(1))
    return [request for request in found if request["kind"] != "other"]


def modules(root: Path) -> list[str]:
    """The Haxe module of each .hx file below a class path root."""
    return sorted(path.relative_to(root).with_suffix("").as_posix().replace("/", ".") for path in root.rglob("*.hx"))


class Checks:
    def __init__(self, executable: list[str], scratch: Path) -> None:
        self.executable = executable
        self.scratch = scratch
        self.failures: list[str] = []
        self.log = scratch / "haxe-server.log"
        self.log.touch()
        self.environment = {
            **os.environ,
            "PATH": str(tools(scratch / "tools", self.log)) + os.pathsep + os.environ.get("PATH", ""),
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
        write(self.dev / SOURCE / "Site.hx", SITE)
        write(self.dev / SOURCE / "Kitchen.hx", KITCHEN)
        write(self.dev / SOURCE / "Shelf.hx", SHELF)
        write(self.dev / SOURCE / "Notes.hx", NOTES)
        self.cold = scratch / "cold" / SLUG
        shutil.copytree(self.dev, self.cold, symlinks=True)

    def check(self, name: str, problems: list[str]) -> None:
        if problems:
            self.failures.append(name + ": " + "; ".join(problems))
            print(f"✗ {name}\n  " + "\n  ".join(problems), flush=True)
        else:
            print(f"✓ {name}", flush=True)

    def cold_build(self) -> subprocess.CompletedProcess[str]:
        """Copy the dev project's source into the cold project and build it there without a server."""
        for relative in ("src", "test", "assets"):
            shutil.rmtree(self.cold / relative, ignore_errors=True)
            if (self.dev / relative).exists():
                shutil.copytree(self.dev / relative, self.cold / relative, symlinks=True)
        return subprocess.run(
            self.executable + ["build", "--json"],
            cwd=self.cold,
            env=self.environment,
            text=True,
            capture_output=True,
            check=False,
            timeout=900,
        )

    def compare(self) -> list[str]:
        problems = []
        tree = subprocess.run(["diff", "-r", str(self.dev / PLUGIN), str(self.cold / PLUGIN)], text=True, capture_output=True, check=False)
        if tree.returncode != 0:
            problems.append("diff -r of the plugin folders:\n" + (tree.stdout + tree.stderr)[:3000])
        archive = subprocess.run(["cmp", str(self.dev / ZIP), str(self.cold / ZIP)], text=True, capture_output=True, check=False)
        if archive.returncode != 0:
            problems.append("cmp of the ZIPs: " + (archive.stdout + archive.stderr).strip())
        return problems

    def snapshot(self) -> dict[str, bytes]:
        root = self.dev / PLUGIN
        return {path.relative_to(root).as_posix(): path.read_bytes() for path in sorted(root.rglob("*")) if path.is_file()}

    def step(
        self,
        session: Session,
        name: str,
        edit,
        fails: bool = False,
        fresh: tuple[str, ...] = (),
        exact: bool = False,
        only_typing: bool = False,
        new_server: bool = False,
    ) -> None:
        """One edit. `fails`: the source does not compile. `fresh`: requests whose defines change, so they start a new cache.
        `exact`: the typing request must type again exactly the project's modules. `only_typing`: the build stops after typing.
        `new_server`: the step stops the server, so wphx dev must start exactly one new one; in any other step it must keep it."""
        before = len(session.events)
        log_start = len(self.log.read_text(encoding="utf-8", errors="replace").splitlines())
        published_before = self.snapshot()
        started = time.monotonic()
        edit()
        outcome_index = session.settle(before)
        seconds = session.arrivals[outcome_index] - started
        outcome = session.events[outcome_index]
        messages = sorted(
            str(value["payload"].get("diagnostic", {}).get("message", ""))
            for value in session.events[before:outcome_index + 1]
            if value.get("event") == "diagnostic" and value.get("status") == "failed"
        )
        cold = self.cold_build()
        cold_messages = sorted(
            str(value["payload"].get("diagnostic", {}).get("message", ""))
            for value in (json.loads(line) for line in cold.stdout.splitlines() if line.startswith("{"))
            if value.get("event") == "diagnostic" and value.get("status") == "failed"
        )
        problems: list[str] = []
        replaced = [value for value in session.events[before:outcome_index + 1] if value.get("event") == "compiler-server-ready"]
        warnings = [
            str(value["payload"].get("diagnostic", {}).get("message", ""))
            for value in session.events[before:outcome_index + 1]
            if value.get("event") == "diagnostic" and value["payload"].get("diagnostic", {}).get("code") == "WPHX2100"
        ]
        if new_server and len(replaced) != 1:
            problems.append(f"expected wphx dev to start one new compile server, it started {len(replaced)}")
        elif not new_server and (replaced or warnings):
            # A replaced server starts with an empty cache, which would hide what the step checks.
            problems.append(f"wphx dev replaced its compile server: {warnings}")
        if not fails:
            if outcome.get("event") != "build-published":
                problems.append(f"wphx dev did not publish: {messages}")
            elif cold.returncode != 0:
                problems.append(f"wphx dev published, but the cold wphx build exited {cold.returncode}: {cold.stderr.strip()[:2000]}")
            else:
                problems.extend(self.compare())
        else:
            if outcome.get("event") != "build-retained":
                problems.append("wphx dev published a source that does not compile")
            if cold.returncode == 0:
                problems.append("the cold wphx build passed a source that does not compile")
            if not messages or messages != cold_messages:
                problems.append(f"wphx dev reported {messages}, the cold build {cold_messages}")
            if self.snapshot() != published_before:
                problems.append("wphx dev changed its published plugin although the build failed")
        served = requests(self.log, log_start)
        kinds = [str(request["kind"]) for request in served]
        if only_typing and kinds != ["typing"]:
            problems.append(f"expected only a typing request, found {kinds}")
        elif not only_typing and not fails and kinds != list(REQUEST_KINDS):
            problems.append(f"expected the requests {list(REQUEST_KINDS)}, found {kinds}")
        project = set(modules(self.dev / "src")) | set(modules(self.dev / "test"))
        for request in served:
            if request["kind"] in fresh:
                continue
            retyped = sorted(set(request["retyped"]))
            if int(request["reused"]) == 0:
                problems.append(f"the {request['kind']} request reused no module")
            outside = [module for module in retyped if module not in project and module != PRIVATE_ENTRY]
            if outside:
                problems.append(f"the {request['kind']} request typed again modules outside the project: {outside}")
            if exact and request["kind"] == "typing" and retyped != sorted(project):
                problems.append(f"the typing request typed again {retyped}, expected every project module {sorted(project)}")
        counts = ", ".join(
            f"{request['kind']} typed {request['classes']} classes ({len(set(request['retyped']))} cached modules again, {request['reused']} reused)"
            for request in served
        )
        print(f"  {name}: {outcome.get('event')} after {seconds:.1f} s; server: {counts}", flush=True)
        self.check(f"{name}: warm wphx dev matches a cold wphx build", problems)

    def stop_server(self) -> None:
        """Stop the compile server that wphx dev owns, as a crash would."""
        lease = json.loads((self.dev / ".wphx/runtime/compiler-server.json").read_text())
        # "[-]-wait" matches "--wait" without being read as an option.
        pattern = f"[-]-wait {lease['port']}"
        subprocess.run(["pkill", "-f", pattern], check=False)
        deadline = time.monotonic() + 30
        while subprocess.run(["pgrep", "-f", pattern], capture_output=True, check=False).returncode == 0:
            if time.monotonic() > deadline:
                raise SystemExit("the compile server did not stop")
            time.sleep(0.2)

    def run(self) -> None:
        session = Session(self.executable, self.dev, self.environment)
        try:
            ready = session.wait_for(lambda value: value.get("event") == "watch-ready", 0)
            initial = session.events[: ready + 1]
            problems = []
            if not any(value.get("event") == "compiler-server-ready" for value in initial):
                problems.append("wphx dev did not start its compile server")
            if not any(value.get("event") == "build-published" for value in initial):
                problems.append("the initial build did not publish")
            self.check("wphx dev starts its compile server and publishes", problems)
            if problems:
                return
            cold = self.cold_build()
            self.check(
                "the initial build matches a cold wphx build",
                [f"the cold build exited {cold.returncode}: {cold.stderr.strip()[:2000]}"] if cold.returncode != 0 else self.compare(),
            )
            source = self.dev / SOURCE
            self.step(session, "an asset only", lambda: write(self.dev / "assets/brand.txt", "brand 1\n"), exact=True)
            self.step(session, "a comment", lambda: replace(source / "Kitchen.hx", "// note 0", "// note 1"))
            self.step(session, "a module the entry point does not import", lambda: replace(source / "Notes.hx", "return 1;", "return 2;"))
            self.step(session, "a code change", lambda: replace(source / "Kitchen.hx", 'return "[" + title + "]";', 'return "(" + title + ")";'))

            def same_second() -> None:
                path = source / "Kitchen.hx"
                kept = path.stat()
                replace(path, 'return "(" + title + ")";', 'return "<" + title + ">";')
                os.utime(path, ns=(kept.st_atime_ns, kept.st_mtime_ns))

            self.step(session, "a code change that keeps the file's time", same_second)

            def add_hook() -> None:
                replace(source / "Kitchen.hx", "\t}\n}\n", "\t}\n" + OPEN_METHOD + "}\n")
                replace(source / "Site.hx", "Hook.filter(Hooks.theTitle, Kitchen.label)", "Hook.filter(Hooks.theTitle, Kitchen.label), " + SECOND_HOOK)

            def remove_hook() -> None:
                replace(source / "Site.hx", ", " + SECOND_HOOK, "")
                replace(source / "Kitchen.hx", OPEN_METHOD, "")

            self.step(session, "a second hook", add_hook, fresh=("private PHP",))
            self.step(session, "the second hook removed", remove_hook)

            def add_markup() -> None:
                write(source / "markup/Badge.hx", BADGE)
                replace(source / "Site.hx", "import wordpresshx.WordPress;", "import warm.check.markup.Badge;\nimport wordpresshx.WordPress;")
                replace(source / "Site.hx", "Hook.filter(Hooks.theTitle, Kitchen.label)", "Hook.filter(Hooks.theTitle, Kitchen.label), " + MARKUP_HOOK)

            self.step(session, "a markup package", add_markup, fresh=REQUEST_KINDS)
            self.step(session, "an asset only, with a markup package", lambda: write(self.dev / "assets/brand.txt", "brand 2\n"), exact=True)
            # Stock typing reads only the signature of a markup function; reflaxe.php types its body.
            self.step(
                session,
                "an error in a markup function",
                lambda: replace(source / "markup/Badge.hx", MARKUP_RETURN, "return 1;"),
                fails=True,
                only_typing=True,
            )
            self.step(session, "the markup error fixed", lambda: replace(source / "markup/Badge.hx", "return 1;", MARKUP_RETURN))

            def rename() -> None:
                text = (source / "Kitchen.hx").read_text(encoding="utf-8").replace("class Kitchen", "class Pantry")
                write(source / "Pantry.hx", text)
                site = (source / "Site.hx").read_text(encoding="utf-8")
                write(source / "Site.hx", site.replace("Kitchen.", "Pantry."))
                (source / "Kitchen.hx").unlink()

            self.step(session, "the callback class renamed", rename, fresh=("private PHP",))
            self.step(session, "a type error", lambda: replace(source / "Pantry.hx", 'return "<" + title + ">";', "return 1;"), fails=True)
            self.step(session, "the type error fixed", lambda: replace(source / "Pantry.hx", "return 1;", 'return "<" + title + ">";'))

            started = len(session.events)

            def stop_then_edit() -> None:
                self.stop_server()
                # wphx dev reports the exit (WPHX2100) before the edit, so the rebuild starts a new server.
                session.wait_for(
                    lambda value: value.get("event") == "diagnostic" and value["payload"].get("diagnostic", {}).get("code") == "WPHX2100", started
                )
                replace(source / "Pantry.hx", "// note 1", "// note 2")

            self.step(session, "a comment after the compile server stopped", stop_then_edit, fresh=REQUEST_KINDS, new_server=True)
        finally:
            # A request names the directory as written (/var/...) and as its working directory (/private/var/... on macOS).
            directories = sorted(
                {
                    os.path.realpath(found)
                    for found in re.findall(r"(/[^,\]]*/wordpresshx-compile-server-[^/,\]]+)/", self.log.read_text(errors="replace"))
                }
            )
            status = session.stop()
            problems = []
            if status != 130:
                problems.append(f"wphx dev exited {status} after SIGINT, expected 130")
            if len(directories) != 2:
                problems.append(f"expected the private directories of two servers, found {directories}")
            left = [directory for directory in directories if Path(directory).exists()]
            if left:
                problems.append(f"private directories still there after shutdown: {left}")
            self.check("Ctrl-C stops wphx dev and no private directory remains", problems)


def main() -> None:
    executable = [sys.argv[1]] if len(sys.argv) > 1 else ["node", str(PACKAGE / "build/wphx.js")]
    temporary_parent = Path(os.environ.get("TMPDIR", "/tmp")).resolve()
    with tempfile.TemporaryDirectory(prefix="wordpresshx-warm-server-", dir=temporary_parent) as directory:
        checks = Checks(executable, Path(directory).resolve())
        checks.run()
    if checks.failures:
        raise SystemExit("warm compile server checks failed:\n" + "\n".join(checks.failures))
    print("warm compile server checks passed")


if __name__ == "__main__":
    main()
