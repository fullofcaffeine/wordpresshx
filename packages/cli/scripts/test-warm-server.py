#!/usr/bin/env python3
"""Check that `wphx dev` builds through a warm Haxe compile server exactly what a cold `wphx build` builds.

Run it after `npm --prefix packages/cli run build`:

    python3 packages/cli/scripts/test-warm-server.py [--part 1|2] [<wphx executable>]

The default executable is packages/cli/build/wphx.js, run with node. The steps
below are in two parts, each with a new plugin and a wphx dev session of its
own: part 1 has steps 1 to 15, part 2 the others. Without --part both run, one
after the other. CI runs each part as its own step of the dev-warm lane of the
haxe job: one session for all steps took up to nine minutes.

`wphx dev --services=none` types the plugin, checks its settings and compiles
its private PHP through one `haxe --wait` server for the whole session. Haxe
reuses the typed module of a file whose time, in whole seconds, has not
changed, and does not run that module's macros again, so a cached module must
never change what a build writes. The test makes one plugin with `wphx new
plugin` (a hook callback, a REST route and a settings page), starts `wphx dev`,
and edits it step by step. After each step it builds the same source with a
cold `wphx build` (no server) in a new copy of the project made before any
build; only the PHP quality receipt of the previous cold build comes along, as
it decides whether the PHP tools run, never what is published. The output
roots of both builds (the plugin folder, the plan `.wphx/plugin-plan.json` and
the emission record) and their ZIPs must be the same bytes (`diff -r`, `cmp`).
A step whose source does not compile must fail in both with the same
messages, and `wphx dev` must keep its last plugin; every other step must
publish. When a step leaves the plugin files, ZIP, plan and emission record as
they were, `wphx dev` writes nothing and reports the build as published with
the reason `unchanged`; the test says by hand which steps those are (marked
"unchanged" below). Two things may differ, and the comparison leaves out
exactly them:

- `wphx dev` runs the full PHP quality gate after publishing, so its plugin
  carries the PHP quality report `.wphx/php-quality.json`, and its ownership
  manifest `_GeneratedFiles.json` names the gate's validator, only when it
  could reuse a passing result. On a published step the report may be absent
  from `wphx dev`'s plugin (if present, it must be the same bytes), and the
  manifests are compared without the gate's validator, its report's entry,
  the validator's id in each file's list, and the two digests computed over
  them (`manifestDigest`, `generationSha256`).
- After an unchanged step, the files that record the inputs of a build still
  name the source `wphx dev` last published, so the effective inputs
  `.wphx/effective-inputs.json` and the whole manifest are left out too.

The steps, in order:

1. an asset is added, so no Haxe file changes (unchanged). A server that
   reused the entry point's typed module would not run `WordPress.plugin`,
   would write no plugin plan, and wphx would publish the project as one
   without a plugin;
2. a comment in the callback module, rewritten in place (unchanged): only a
   line comment's text changed, so wphx dev must compile nothing and send no
   request (test-dev-comment-saves.py checks that rule in detail); 3. a
   module the entry point does not import (unchanged); 4. a code change in
   the callback;
5. another code change in the callback, after which the test sets the file's
   modification time back to the one it had: an edit within the same second.
   A server that reused that module would compile the old code;
6. a code change in a helper that only the callback module uses, and 7. a
   change in it within the same second;
8. a second hook; 9. that hook removed again;
10. the settings class: a default, 11. a label, 12. a new field;
    Then a post type that two modules read, and each module without its read:
    the first read that Haxe types adds the function that all of them share;
13. a comment in a test (unchanged), 14. a type error in it, then 15. its fix
    (unchanged);

Part 2 starts with the plugin as `wphx new plugin` and the test made it:

16. a markup package with a server HXX hook callback;
17. an asset (unchanged). A server that reused the markup class would
    find it extern, which the boundary check made it after the earlier
    typing, and would refuse it as a hook callback;
18. an error in the markup function's body, which only the reflaxe.php compile
    types, then 19. its fix (unchanged). The build of step 18 stops after a
    passing typing request (the test checks that it is the only request), so
    the typing request of step 19 is the next request in the same cache. A server that
    kept the macro statics of the previous request fails there with "A project
    may declare exactly one WordPress plugin". (When the settings check and the
    private PHP compile run in between, as in every passing build, Haxe gives
    the macro classes new static storage.)
20. the callback class renamed (file, class and its uses in the entry point);
21. a type error, then 22. its fix (unchanged). After each typing error
    (steps 14 and 21) `wphx dev` checks the server's error with a direct
    compile in the background; the test waits for that compile (a `haxe` on
    PATH that writes a plan) to end, and wphx dev must keep its server and
    print no `WPHX2104`;
    Then a value that can be null where the type has none, in a new file and in a
    file that the server has typed before, and the fix of both: the null
    safety that wphx turns on must find the same with the server as without;
23. the server's typing folder made read-only, then a space before a
    comment (unchanged; whitespace outside a comment, so wphx dev compiles
    it, as in the steps below that name a space): the server's typing compile cannot write its plan and fails with an error
    that the source does not have. `wphx dev` must report it, then find it
    wrong with its background direct compile, warn once (`WPHX2104`), drop
    the server and build again directly, publishing what a cold build
    publishes; 24. a space, on the new server that `wphx dev` must start;
25. the working directory of the typing compile's server removed, then a
    space (unchanged). That server answers every request with status 0 and
    no output, so its typing request writes no plan; `wphx dev` must compile
    directly, warn once (`WPHX2104`) and publish what a cold build publishes,
    not a project without its plugin; 26. a space, on a new server;
27. that working directory and `WordPress.plugin` removed in one
    save: the direct compile also writes no plan, so `wphx dev` publishes the
    project without its plugin, as a cold build does, and still drops the
    server (`WPHX2100`), which never showed that it compiled; 28.
    `WordPress.plugin` restored, on a new server;
29. the server's private directory removed, then a space (unchanged):
    `wphx dev` must warn once (`WPHX2100`), compile directly and publish what
    a cold build publishes; 30. a space, on a new server again;
31. the compile server is stopped, then a space (unchanged): `wphx dev`
    starts a new server in a new private directory. In every other step it
    must keep its server; a new one would start with an empty cache and hide
    what the step checks.

The `haxe` on PATH is a link to a `haxeshim.js` of the test's own, so wphx dev
takes it for the Lix shim and sends its requests with the Haxe binary that
the shim runs; the script records each call, adds `-v` when it starts the
server, and runs the real Lix shim. In every step, no compile-server request
(`--connect`) may go through it: the server's requests come from the binary.
The test also reads the server's own log. Every request must reuse cached modules and
type again only the project's own modules (and the private entry that imports
them), except a request whose defines changed in that step, which starts a new
cache: the private PHP compile when the planned callbacks change, all three
when the markup package appears, and all after the server is stopped. In the
two asset steps the typing request must type again exactly the project's
modules. After Ctrl-C, no private directory of a session's servers (one in
part 1, six in part 2) may remain. The script prints, for each step, how long
`wphx dev` took and how many classes each server request typed.
"""

from __future__ import annotations

import argparse
import importlib.util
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
REPOSITORY = PACKAGE.parents[1]
PARTS = (1, 2)
SLUG = "warm-check"
SOURCE = Path("src/warm/check")
OUTPUT = Path("build/wordpress")
PLUGIN = OUTPUT / SLUG
RECEIPT = Path(".wphx/runtime/php-quality-reuse.json")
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
\t\treturn {items: Counter.scale(items)};
\t}
}
"""

COUNTER = """package warm.check;

/** A helper that only Kitchen uses: the entry point reaches it through Kitchen. */
final class Counter {
\tpublic static function scale(items:Int):Int {
\t\treturn items * 1;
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

# The entry point without WordPress.plugin; SiteTest still reads `Site.definition.target`.
NO_PLUGIN_SITE = """package warm.check;

/** No plugin any more: the definition no longer calls WordPress.plugin. */
final class Site {
\tpublic static final definition:wordpresshx.WordPress.PluginDefinition = {target: wordpresshx.WordPress.WordPressTarget.Plugin};
}
"""
# The ZIP of a project without a plugin.
PROJECT_ZIP = Path("dist") / "wordpress-hx.zip"

SECOND_HOOK = "Hook.action(Hooks.init, Kitchen.open)"
OPEN_METHOD = "\n\tpublic static function open():Void {}\n"
MARKUP_HOOK = "Hook.filter(Hooks.theTitle, Badge.decorate, Priority.of(20))"
NULL_JAR = """package warm.check;

final class Jar {
	public static function first(texts:Array<String>):Null<String> {
		return texts.length == 0 ? null : texts[0];
	}

	public static function text(texts:Array<String>):String {
		return first(texts);
	}
}
"""

# A post type whose posts two modules read. The private PHP has one function that reads the post meta, for every call.
JAM = """package warm.check;

/** A jam, the post type `warm_check_jam`. */
@:structInit final class Jam {
	public final fruit = "plum";
}
"""
JAM_READ = "wordpresshx.api.Posts.find(Jam, items) == null ? 0 : 1"

MARKUP_RETURN = 'return <span class="warm-badge">{title}</span>;'
REQUEST_KINDS = ("typing", "settings check", "private PHP")
# A module outside the project that the private PHP compile types again when a callback it calls changes.
PRIVATE_ENTRY = "wordpresshx.privateentry.Entry"
# The line that the recording `haxe` writes when a call ends, with the exit status.
CALL_END = "call-ended"


def load_contract():
    """scripts/project-cli/test-contract.py, for its closed schema validator and event checks."""
    spec = importlib.util.spec_from_file_location("project_cli_contract", REPOSITORY / "scripts/project-cli/test-contract.py")
    if spec is None or spec.loader is None:
        raise SystemExit("cannot load scripts/project-cli/test-contract.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


# Every event that a Session reads must pass the closed event schema and the event checks of test-contract.py.
CONTRACT = load_contract()
EVENT_VALIDATOR = CONTRACT.ClosedSchemaValidator(json.loads((REPOSITORY / "schemas/cli-event.schema.json").read_text()))


def compile_server_groups(project: Path, parent: int) -> list[int]:
    """The process groups of the compile servers that the running wphx dev `parent` started in `project`.

    `wphx dev` starts its compile server in the project, as its child, in a process group of its own: the Lix shim (or
    `haxe --wait`) and the real Haxe server that the shim starts. Another wphx dev in the same project has its own
    server; other programs' servers (an editor's, another worktree's) run elsewhere. Call it while `parent` runs: once
    it has exited, its server has another parent."""
    listing = subprocess.run(["ps", "-A", "-o", "pid=,ppid=,pgid=,args="], text=True, capture_output=True, check=True)
    candidates: dict[int, int] = {}
    for line in listing.stdout.splitlines():
        fields = line.split(None, 3)
        if len(fields) == 4 and int(fields[1]) == parent and "--wait" in fields[3].split():
            candidates[int(fields[0])] = int(fields[2])
    if not candidates:
        return []
    directories: dict[int, str] = {}
    if sys.platform.startswith("linux"):
        for pid in candidates:
            try:
                directories[pid] = os.readlink(f"/proc/{pid}/cwd")
            except OSError:
                pass
    else:
        found = subprocess.run(
            ["lsof", "-a", "-d", "cwd", "-p", ",".join(str(pid) for pid in candidates), "-Fn"],
            text=True,
            capture_output=True,
            check=False,
        )
        current: int | None = None
        for line in found.stdout.splitlines():
            if line.startswith("p"):
                current = int(line[1:])
            elif line.startswith("n") and current is not None:
                directories[current] = line[1:]
    root = str(project.resolve())
    return sorted({candidates[pid] for pid, directory in directories.items() if directory == root})


def group_alive(group: int) -> bool:
    try:
        os.killpg(group, 0)
    except ProcessLookupError:
        return False
    except PermissionError:
        return True
    return True


def remove_working_directory(port: int, scratch: Path, haxerc: Path) -> None:
    """Leave the Haxe server on `port` in a working directory that no longer exists: a server works in the directory of its
    last request. Haxe 4.3.7 then answers every request with status 0 and no output. The request comes from the Haxe binary
    that the Lix shim runs, so that the tools below record no call."""
    root = os.environ.get("HAXE_ROOT") or os.environ.get("HAXESHIM_ROOT") or str(Path.home() / "haxe")
    binary = Path(root) / "versions" / json.loads(haxerc.read_text())["version"] / "haxe"
    directory = scratch / "removed-working-directory"
    directory.mkdir()
    subprocess.run([str(binary), "--connect", str(port), "-version"], cwd=directory, check=True, capture_output=True, timeout=60)
    directory.rmdir()


def reap_compile_servers(groups: list[int], grace: float) -> list[int]:
    """Kill the process groups of `groups` (compile_server_groups) that still run after `grace` seconds; those groups.

    wphx dev sends its server SIGKILL as it exits, and the kernel ends the processes when it next runs them, so a
    server that is still there right after the exit gets that long to go. A test calls this after wphx dev ended, so that
    it never leaves a server behind, also when it had to kill wphx dev."""
    left = [group for group in groups if group_alive(group)]
    deadline = time.monotonic() + grace
    while left and time.monotonic() < deadline:
        time.sleep(0.05)
        left = [group for group in left if group_alive(group)]
    for group in left:
        try:
            os.killpg(group, signal.SIGKILL)
        except ProcessLookupError:
            pass
    return left


class Session:
    """`wphx dev --services=none --json`, with its event stream read in the background.

    Each stdout line must be an event that passes `validate_cli_event` of scripts/project-cli/test-contract.py: the
    closed event schema and no absolute path of this machine, the home folder or the project. `wait_for` and `stop`
    raise the contract's ContractError, not the SystemExit of a timeout, once a line does not. A session may end
    with SIGKILL, so the run as a whole (its order and final exit code) is checked by the scaffold DevSession and the
    dev-loop test, not here."""

    def __init__(self, executable: list[str], project: Path, environment: dict[str, str]) -> None:
        self.events: list[dict[str, object]] = []
        # When each event arrived (time.monotonic()), by index.
        self.arrivals: list[float] = []
        self.errors: list[str] = []
        # Why each event that fails the event contract fails it.
        self.invalid: list[str] = []
        self.roots = (str(Path.home()), str(project), str(project.resolve()))
        self.project = project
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
        self.reader = threading.Thread(target=self._read, daemon=True)
        self.reader.start()
        threading.Thread(target=self._read_errors, daemon=True).start()

    def _read(self) -> None:
        assert self.process.stdout is not None
        for line in self.process.stdout:
            try:
                value = json.loads(line)
            except json.JSONDecodeError:
                value = {"event": "unparsed", "text": line}
                self.invalid.append(f"stdout line {len(self.events) + 1} is not JSON: {line[:200]!r}")
            else:
                try:
                    location = CONTRACT.cli_event_location(value, len(self.events) + 1)
                    CONTRACT.validate_cli_event(value, EVENT_VALIDATOR, location, self.roots)
                except CONTRACT.ContractError as error:
                    self.invalid.append(str(error))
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
                self.fail_on_invalid_events()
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
            # A rebuild that starts after this one ends (an edit seen late) has its own outcome. A
            # file event that leaves the inputs as they were is only reported (change-detected,
            # then stage-skipped) and starts no build, so only rebuild-scheduled counts.
            time.sleep(1.5)
            with self.condition:
                later = [index for index in range(outcome + 1, len(self.events)) if self.events[index].get("event") == "rebuild-scheduled"]
            if not later:
                return outcome
            outcome = self.wait_for(lambda value: value.get("event") in ("build-published", "build-retained"), later[0])

    def fail_on_invalid_events(self) -> None:
        if self.invalid:
            raise CONTRACT.ContractError("wphx dev --json printed events that fail the event contract:\n" + "\n".join(self.invalid))

    def stop(self) -> int:
        """Ctrl-C, as a terminal sends it; the exit status. wphx dev must stop its compile server: one left running in
        the project is killed here and fails the test, unless wphx dev did not exit in time and was killed."""
        servers: list[int] = []
        if self.process.poll() is None:
            servers = compile_server_groups(self.project, self.process.pid)
            os.killpg(self.process.pid, signal.SIGINT)
        killed = False
        try:
            status = self.process.wait(timeout=60)
        except subprocess.TimeoutExpired:
            # SIGKILL ends wphx dev without its shutdown, and its compile server leads a group of its own.
            os.killpg(self.process.pid, signal.SIGKILL)
            status = self.process.wait()
            killed = True
        left = reap_compile_servers(servers, 0 if killed else 10)
        self.read_to_end()
        self.fail_on_invalid_events()
        if left and not killed:
            raise SystemExit(f"wphx dev exited {status} and left its compile server running (process groups {left}); the test killed it")
        return status

    def read_to_end(self) -> None:
        """After the process ended: wait until the reader reaches the end of stdout.

        The last events, such as command-completed, can still be in the pipe when the process has exited, and a
        loaded machine can take seconds to schedule the reader. The pipe closes once wphx dev has exited, since
        nothing it starts shares it; the limit only reports a pipe that stays open."""
        self.reader.join(timeout=60)
        if self.reader.is_alive():
            raise SystemExit("the stdout of wphx dev was still open 60 s after it exited: a process it started holds it")


def source_maps(project: Path) -> dict[str, bytes]:
    """The source maps of a plugin's scripts, which `wphx trace` reads; a plugin without scripts has none."""
    return {str(path.relative_to(project)): path.read_bytes() for path in project.glob("dist/*-source-maps/**/*.map")}


def without_quality_gate(manifest: dict[str, object]) -> dict[str, object]:
    """An ownership manifest without the PHP quality gate's validator, report entry and validator ids, and without the
    two digests computed over them, which is all that may differ when wphx dev ran the gate after publishing."""
    gate = "wphx.plugin-php-quality"
    result = json.loads(json.dumps(manifest))
    result.pop("manifestDigest", None)
    result["inputs"].pop("generationSha256", None)
    result["validators"] = [item for item in result["validators"] if item["validatorId"] != gate]
    result["files"] = [
        {**item, "validatorIds": [value for value in item["validatorIds"] if value != gate]}
        for item in result["files"]
        if not item["path"].endswith("/.wphx/php-quality.json")
    ]
    return result


def save(path: Path, content: bytes) -> None:
    """Replace a file in one step. write_text empties it first, and wphx dev, which reads its inputs again as soon as a
    build ends, could then build the empty file."""
    # In the temporary directory, which also holds the project: a second file beside `path` would be a change of its own.
    handle, partial = tempfile.mkstemp(prefix="wordpresshx-save-")
    with os.fdopen(handle, "wb") as file:
        file.write(content)
    os.chmod(partial, path.stat().st_mode if path.exists() else 0o644)
    os.replace(partial, path)


def write(path: Path, text: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    save(path, text.encode("utf-8"))


def replace(path: Path, old: str, new: str) -> None:
    text = path.read_text(encoding="utf-8")
    if text.count(old) != 1:
        raise SystemExit(f"edit anchor {old!r} is not in {path} exactly once")
    save(path, text.replace(old, new).encode("utf-8"))


def tools(directory: Path, log: Path, calls: Path) -> Path:
    """`haxe`, a link to a `haxeshim.js` that records each call in `calls` and starts the compile server with -v,
    writing its log to `log`, next to the real `lix` and `haxelib`. As a link to `haxeshim.js` it is the Lix shim
    for wphx dev, which then sends its requests with the Haxe binary instead."""
    real_lix = shutil.which("lix")
    if real_lix is None or not (Path(real_lix).parent / "haxe").exists():
        raise SystemExit("the warm server check requires lix and its haxe shim on PATH")
    # wphx uses the haxe next to the first lix on PATH for its Lix-scoped compiles.
    haxe = Path(real_lix).parent / "haxe"
    haxelib = Path(real_lix).parent / "haxelib"
    directory.mkdir()
    wrapper = directory / "haxeshim.js"
    wrapper.write_text(
        "#!/bin/sh\n"
        f'printf \'%s\\n\' "$*" >>{shlex.quote(str(calls))}\n'
        'if [ "$1" = --wait ]; then\n'
        f'  exec {shlex.quote(str(haxe))} -v "$@" >>{shlex.quote(str(log))} 2>&1\n'
        "fi\n"
        f'{shlex.quote(str(haxe))} "$@"\n'
        "status=$?\n"
        # The end of each call, so that a check can wait for a background compile to finish.
        f'printf \'%s %s\\n\' "{CALL_END}" "$status" >>{shlex.quote(str(calls))}\n'
        'exit "$status"\n'
    )
    wrapper.chmod(0o755)
    (directory / "haxe").symlink_to(wrapper)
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
    """The Haxe module of each .hx file below a class path root; an `import.hx` holds a package's imports and is no module."""
    return sorted(
        path.relative_to(root).with_suffix("").as_posix().replace("/", ".") for path in root.rglob("*.hx") if path.name != "import.hx"
    )


class Checks:
    def __init__(self, executable: list[str], scratch: Path) -> None:
        self.executable = executable
        self.scratch = scratch
        self.failures: list[str] = []
        self.log = scratch / "haxe-server.log"
        self.log.touch()
        self.calls = scratch / "path-haxe.log"
        self.calls.touch()
        self.environment = {
            **os.environ,
            "PATH": str(tools(scratch / "tools", self.log, self.calls)) + os.pathsep + os.environ.get("PATH", ""),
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
        write(self.dev / SOURCE / "Counter.hx", COUNTER)
        # A copy before any build: every cold build starts from a new copy of it.
        self.template = scratch / "template" / SLUG
        shutil.copytree(self.dev, self.template, symlinks=True)
        self.cold: Path | None = None
        self.cold_builds = 0

    def check(self, name: str, problems: list[str]) -> None:
        if problems:
            self.failures.append(name + ": " + "; ".join(problems))
            print(f"✗ {name}\n  " + "\n  ".join(problems), flush=True)
        else:
            print(f"✓ {name}", flush=True)

    def cold_build(self) -> subprocess.CompletedProcess[str]:
        """Build the dev project's current source without a server, in a new copy of the project made before any build."""
        previous = self.cold
        self.cold_builds += 1
        cold = self.scratch / f"cold-{self.cold_builds}" / SLUG
        shutil.copytree(self.template, cold, symlinks=True)
        for relative in ("src", "test", "assets"):
            shutil.rmtree(cold / relative, ignore_errors=True)
            if (self.dev / relative).exists():
                shutil.copytree(self.dev / relative, cold / relative, symlinks=True)
        if previous is not None:
            # Only the PHP quality receipt comes along: it decides whether the PHP tools run again,
            # never what is published, and running them for every step would take minutes.
            receipt = previous / RECEIPT
            if receipt.is_file():
                (cold / RECEIPT).parent.mkdir(parents=True, exist_ok=True)
                shutil.copy2(receipt, cold / RECEIPT)
            shutil.rmtree(previous.parent)
        self.cold = cold
        return subprocess.run(
            self.executable + ["build", "--json"],
            cwd=cold,
            env=self.environment,
            text=True,
            capture_output=True,
            check=False,
            timeout=900,
        )

    def compare(self, unchanged: bool, archive: Path = ZIP) -> list[str]:
        """The whole output root (the plugin folder, the plan `.wphx/plugin-plan.json` and the emission record) and the ZIP,
        leaving out only what may differ (see the module comment). `unchanged`: wphx dev published nothing in this step."""
        assert self.cold is not None
        problems = []
        # Compared below, or left out on an unchanged step: the PHP quality report and the ownership manifest.
        skipped = ["-x", "php-quality.json", "-x", "_GeneratedFiles.json"]
        if unchanged:
            # wphx dev wrote nothing, so this record of the inputs still names the source it last published.
            skipped += ["-x", "effective-inputs.json"]
        tree = subprocess.run(
            ["diff", "-r", *skipped, str(self.dev / OUTPUT), str(self.cold / OUTPUT)], text=True, capture_output=True, check=False
        )
        if tree.returncode != 0:
            problems.append("diff -r of the output roots:\n" + (tree.stdout + tree.stderr)[:3000])
        report = OUTPUT / ".wphx/php-quality.json"
        if (self.dev / report).exists() and (self.dev / report).read_bytes() != (self.cold / report).read_bytes():
            problems.append("wphx dev published a PHP quality report that differs from the cold build's")
        if not unchanged:
            manifest = OUTPUT / "_GeneratedFiles.json"
            dev, cold = (without_quality_gate(json.loads((root / manifest).read_text())) for root in (self.dev, self.cold))
            if dev != cold:
                problems.append("the ownership manifests differ beyond the PHP quality gate's entries")
        compared = subprocess.run(["cmp", str(self.dev / archive), str(self.cold / archive)], text=True, capture_output=True, check=False)
        if compared.returncode != 0:
            problems.append("cmp of the ZIPs: " + (compared.stdout + compared.stderr).strip())
        if source_maps(self.dev) != source_maps(self.cold):
            problems.append("the source maps beside the ZIPs differ")
        return problems

    def wait_for_typing_check(self, start: int) -> list[str]:
        """Wait for wphx dev's background direct typing compile after call `start` (a `haxe` on PATH without --connect that
        writes a plugin plan) and for every call on PATH to end; problems if there was none."""
        deadline = time.monotonic() + 180
        while True:
            calls = self.calls.read_text(encoding="utf-8").splitlines()[start:]
            ended = [call for call in calls if call.startswith(CALL_END)]
            begun = [call for call in calls if not call.startswith(CALL_END)]
            direct = [call for call in begun if "wordpress-hx-plan-output=" in call and "--connect" not in call.split()]
            if direct and len(ended) == len(begun):
                return []
            if time.monotonic() > deadline:
                return [f"no background direct typing check ran to its end after the server's typing error ({len(begun)} calls, {len(ended)} ended)"]
            time.sleep(0.2)

    def session_root(self) -> Path:
        """The private directory of the current compile server, from its last typing request's plan path."""
        found = re.findall(r"wordpress-hx-plan-output=([^,\]]+)/typing/plugin-plan\.json", self.log.read_text(encoding="utf-8", errors="replace"))
        if not found:
            raise SystemExit("the server log names no typing request")
        return Path(found[-1])

    def requests_through_path(self, start: int) -> list[str]:
        """Problems if a compile-server request after call `start` went through `haxe` on PATH, not the Haxe binary."""
        calls = self.calls.read_text(encoding="utf-8").splitlines()[start:]
        connected = [call for call in calls if "--connect" in call.split() and not call.startswith(CALL_END)]
        return [f"{len(connected)} compile-server requests went through `haxe` on PATH, not the Haxe binary"] if connected else []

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
        unchanged: bool = False,
        checked: bool = False,
        dropped: str | None = None,
        wrong: bool = False,
        archive: Path = ZIP,
        comments_only: bool = False,
    ) -> None:
        """One edit. `fails`: the source does not compile. `fresh`: requests whose defines change, so they start a new cache.
        `exact`: the typing request must type again exactly the project's modules. `only_typing`: the build stops after typing.
        `new_server`: the step stops the server, so wphx dev must start exactly one new one; in any other step it must keep it.
        `unchanged`: the plugin files, ZIP, plan and emission record stay as they were, so wphx dev must publish nothing
        (reason `unchanged`); in any other passing step it must publish them. `checked`: the server reports a typing error,
        so wphx dev checks it with a direct compile in the background; the test waits for that check, which must find the
        same error and keep the server. `dropped`: the step breaks the server, so wphx dev must warn once with this code,
        drop the server and compile directly (the next step then starts a new one). `wrong` (with `dropped`): the server reports
        a typing error that the source does not have; wphx dev must show it, then find it wrong with its background direct
        compile and build again directly. `archive`: the ZIP to compare, which a project without a plugin names differently.
        `comments_only` (with `unchanged`): the save changes only the text of line comments, so wphx dev must compile nothing,
        send the server no request, and report the detail `comments-only` (test-dev-comment-saves.py checks more cases)."""
        before = len(session.events)
        log_start = len(self.log.read_text(encoding="utf-8", errors="replace").splitlines())
        calls_start = len(self.calls.read_text(encoding="utf-8").splitlines())
        published_before = self.snapshot()
        started = time.monotonic()
        edit()
        outcome_index = session.settle(before)
        problems: list[str] = []
        if wrong:
            # The server's error comes first; the background check then finds it wrong and wphx dev builds again directly.
            warned = session.wait_for(
                lambda value: value.get("event") == "diagnostic" and value["payload"].get("diagnostic", {}).get("code") == "WPHX2104", before, timeout=300
            )
            if not any(value.get("event") == "build-retained" for value in session.events[before:warned]):
                problems.append("wphx dev did not report the compile server's error before it found it wrong")
            outcome_index = session.wait_for(lambda value: value.get("event") in ("build-published", "build-retained"), warned)
        seconds = session.arrivals[outcome_index] - started
        outcome = session.events[outcome_index]
        messages = sorted(
            str(value["payload"].get("diagnostic", {}).get("message", ""))
            for value in session.events[before:outcome_index + 1]
            if value.get("event") == "diagnostic" and value.get("status") == "failed"
        ) if not wrong else []
        if checked:
            problems.extend(self.wait_for_typing_check(calls_start))
        cold = self.cold_build()
        cold_messages = sorted(
            str(value["payload"].get("diagnostic", {}).get("message", ""))
            for value in (json.loads(line) for line in cold.stdout.splitlines() if line.startswith("{"))
            if value.get("event") == "diagnostic" and value.get("status") == "failed"
        )
        # Up to now: a background typing check reports after the build's outcome.
        replaced = [value for value in session.events[before:] if value.get("event") == "compiler-server-ready"]
        warnings = [
            str(value["payload"].get("diagnostic", {}).get("code", "")) + " " + str(value["payload"].get("diagnostic", {}).get("message", ""))
            for value in session.events[before:]
            if value.get("event") == "diagnostic" and value["payload"].get("diagnostic", {}).get("code") in ("WPHX2100", "WPHX2104")
        ]
        if dropped is not None:
            if replaced or len(warnings) != 1 or not warnings[0].startswith(dropped + " "):
                problems.append(f"expected one {dropped} warning and no new compile server in this step, found {warnings} and {len(replaced)} new servers")
        elif new_server and len(replaced) != 1:
            problems.append(f"expected wphx dev to start one new compile server, it started {len(replaced)}")
        elif not new_server and (replaced or warnings):
            # A replaced server starts with an empty cache, which would hide what the step checks.
            problems.append(f"wphx dev replaced its compile server: {warnings}")
        if not fails:
            reason = outcome.get("payload", {}).get("reason") if isinstance(outcome.get("payload"), dict) else None
            if outcome.get("event") != "build-published":
                problems.append(f"wphx dev did not publish: {messages}")
            elif unchanged and reason != "unchanged":
                problems.append("wphx dev published a generation that should equal the live one")
            elif comments_only != (outcome.get("payload", {}).get("detail") == "comments-only"):
                problems.append(f"expected {'the' if comments_only else 'no'} detail comments-only, got {outcome.get('payload', {}).get('detail')}")
            elif not unchanged and reason == "unchanged":
                problems.append("wphx dev published nothing for a step that changes the generation")
            elif cold.returncode != 0:
                problems.append(f"wphx dev published, but the cold wphx build exited {cold.returncode}: {cold.stderr.strip()[:2000]}")
            else:
                problems.extend(self.compare(unchanged, archive))
        else:
            if outcome.get("event") != "build-retained":
                problems.append("wphx dev published a source that does not compile")
            if cold.returncode == 0:
                problems.append("the cold wphx build passed a source that does not compile")
            if not messages or messages != cold_messages:
                problems.append(f"wphx dev reported {messages}, the cold build {cold_messages}")
            if self.snapshot() != published_before:
                problems.append("wphx dev changed its published plugin although the build failed")
        problems.extend(self.requests_through_path(calls_start))
        # A dropped server's requests are not checked: the build after the drop compiles directly.
        served = [] if dropped is not None else requests(self.log, log_start)
        kinds = [str(request["kind"]) for request in served]
        if dropped is not None:
            pass
        elif comments_only and kinds:
            problems.append(f"a comments-only save sent the requests {kinds}")
        elif comments_only:
            pass
        elif only_typing and kinds != ["typing"]:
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

    def typing_port(self) -> int:
        """The port of the typing compile's server."""
        return json.loads((self.dev / ".wphx/runtime/compiler-server.json").read_text())["port"]

    def stop_server(self) -> None:
        """Stop the compile server that wphx dev owns, as a crash would."""
        # "[-]-wait" matches "--wait" without being read as an option.
        pattern = f"[-]-wait {self.typing_port()}"
        subprocess.run(["pkill", "-f", pattern], check=False)
        deadline = time.monotonic() + 30
        while subprocess.run(["pgrep", "-f", pattern], capture_output=True, check=False).returncode == 0:
            if time.monotonic() > deadline:
                raise SystemExit("the compile server did not stop")
            time.sleep(0.2)

    def run(self, part: int) -> None:
        """The steps of one part, in one session of wphx dev. Each step stands in one branch below, so it runs in one part."""
        session = Session(self.executable, self.dev, self.environment)
        try:
            ready = session.wait_for(lambda value: value.get("event") == "watch-ready", 0)
            initial = session.events[: ready + 1]
            problems = []
            if not any(value.get("event") == "compiler-server-ready" for value in initial):
                problems.append("wphx dev did not start its compile server")
            if not any(value.get("event") == "build-published" for value in initial):
                problems.append("the initial build did not publish")
            problems.extend(self.requests_through_path(0))
            self.check("wphx dev starts its compile server and publishes", problems)
            if problems:
                return
            source = self.dev / SOURCE
            if part == 1:
                cold = self.cold_build()
                self.check(
                    "the initial build matches a cold wphx build",
                    [f"the cold build exited {cold.returncode}: {cold.stderr.strip()[:2000]}"] if cold.returncode != 0 else self.compare(False),
                )
                self.step(session, "an asset only", lambda: write(self.dev / "assets/brand.txt", "brand 1\n"), exact=True, unchanged=True)
                self.step(session, "a comment", lambda: replace(source / "Kitchen.hx", "// note 0", "// note 1"), unchanged=True, comments_only=True)
                self.step(
                    session, "a module the entry point does not import", lambda: replace(source / "Notes.hx", "return 1;", "return 2;"), unchanged=True
                )
                self.step(session, "a code change", lambda: replace(source / "Kitchen.hx", 'return "[" + title + "]";', 'return "(" + title + ")";'))

                def same_second() -> None:
                    path = source / "Kitchen.hx"
                    kept = path.stat()
                    replace(path, 'return "(" + title + ")";', 'return "<" + title + ">";')
                    os.utime(path, ns=(kept.st_atime_ns, kept.st_mtime_ns))

                self.step(session, "a code change that keeps the file's time", same_second)
                self.step(session, "a code change in a helper that only Kitchen uses", lambda: replace(source / "Counter.hx", "items * 1", "items * 2"))

                def helper_same_second() -> None:
                    path = source / "Counter.hx"
                    kept = path.stat()
                    replace(path, "items * 2", "items * 3")
                    os.utime(path, ns=(kept.st_atime_ns, kept.st_mtime_ns))

                self.step(session, "a change in that helper that keeps the file's time", helper_same_second)

                def add_hook() -> None:
                    replace(source / "Kitchen.hx", "\t}\n}\n", "\t}\n" + OPEN_METHOD + "}\n")
                    replace(source / "Site.hx", "Hook.filter(Hooks.theTitle, Kitchen.label)", "Hook.filter(Hooks.theTitle, Kitchen.label), " + SECOND_HOOK)

                def remove_hook() -> None:
                    replace(source / "Site.hx", ", " + SECOND_HOOK, "")
                    replace(source / "Kitchen.hx", OPEN_METHOD, "")

                self.step(session, "a second hook", add_hook, fresh=("private PHP",))
                # The compile has its earlier defines again, so a new server takes over (RequestServers).
                self.step(session, "the second hook removed", remove_hook, fresh=("private PHP",))
                self.step(session, "a settings default", lambda: replace(source / "Shelf.hx", '= "Fresh";', '= "Ripe";'))
                self.step(session, "a settings label", lambda: replace(source / "Shelf.hx", '@:label("Shelf label")', '@:label("Shelf name")'))
                self.step(
                    session,
                    "a settings field",
                    lambda: replace(source / "Shelf.hx", '= "Ripe";\n', '= "Ripe";\n\n\t@:label("Shelf stocked") public final stocked = true;\n'),
                )

                def add_reads() -> None:
                    write(source / "Jam.hx", JAM)
                    replace(source / "Site.hx", "\t\thooks: [", "\t\tpostTypes: [PostTypes.of(Jam)],\n\t\thooks: [")
                    replace(source / "Kitchen.hx", "Counter.scale(items)}", f"Counter.scale(items) + ({JAM_READ})}}")
                    replace(source / "Counter.hx", "items * 3", f"items * 3 + ({JAM_READ})")

                def swap_reads() -> None:
                    replace(source / "Kitchen.hx", "Counter.scale(items)}", f"Counter.scale(items) + ({JAM_READ})}}")
                    replace(source / "Counter.hx", f" + ({JAM_READ})", "")

                # Haxe types the call of either module first, and that call adds the function that both use: each module once without its call.
                self.step(session, "a post type that two modules read", add_reads)
                self.step(session, "the read in Kitchen removed", lambda: replace(source / "Kitchen.hx", f" + ({JAM_READ})", ""))
                self.step(session, "the read in Counter removed, that in Kitchen back", swap_reads)
                test = self.dev / "test/warm/check/SiteTest.hx"
                self.step(
                    session, "a comment in a test", lambda: replace(test, "package warm.check;\n", "package warm.check;\n\n// test note\n"), unchanged=True
                )
                test_error = 'public static function targetIsTyped():Void {\n\t\tfinal broken:Int = "test";'
                self.step(
                    session,
                    "an error in a test",
                    lambda: replace(test, "public static function targetIsTyped():Void {", test_error),
                    fails=True,
                    only_typing=True,
                    checked=True,
                )
                self.step(
                    session, "the test error fixed", lambda: replace(test, test_error, "public static function targetIsTyped():Void {"), unchanged=True
                )
            else:
                def add_markup() -> None:
                    write(source / "markup/Badge.hx", BADGE)
                    replace(source / "Site.hx", "import wordpresshx.WordPress;", "import warm.check.markup.Badge;\nimport wordpresshx.WordPress;")
                    replace(source / "Site.hx", "Hook.filter(Hooks.theTitle, Kitchen.label)", "Hook.filter(Hooks.theTitle, Kitchen.label), " + MARKUP_HOOK)

                self.step(session, "a markup package", add_markup, fresh=REQUEST_KINDS)
                self.step(
                    session, "an asset only, with a markup package", lambda: write(self.dev / "assets/brand.txt", "brand 2\n"), exact=True, unchanged=True
                )
                # Stock typing reads only the signature of a markup function; reflaxe.php types its body.
                self.step(
                    session,
                    "an error in a markup function",
                    lambda: replace(source / "markup/Badge.hx", MARKUP_RETURN, "return 1;"),
                    fails=True,
                    only_typing=True,
                )
                self.step(session, "the markup error fixed", lambda: replace(source / "markup/Badge.hx", "return 1;", MARKUP_RETURN), unchanged=True)

                def rename() -> None:
                    text = (source / "Kitchen.hx").read_text(encoding="utf-8").replace("class Kitchen", "class Pantry")
                    write(source / "Pantry.hx", text)
                    site = (source / "Site.hx").read_text(encoding="utf-8")
                    write(source / "Site.hx", site.replace("Kitchen.", "Pantry."))
                    (source / "Kitchen.hx").unlink()

                self.step(session, "the callback class renamed", rename, fresh=("private PHP",))
                self.step(session, "a type error", lambda: replace(source / "Pantry.hx", 'return "[" + title + "]";', "return 1;"), fails=True, checked=True)
                self.step(session, "the type error fixed", lambda: replace(source / "Pantry.hx", "return 1;", 'return "[" + title + "]";'), unchanged=True)

                def add_null() -> None:
                    write(source / "Jar.hx", NULL_JAR)
                    replace(source / "Pantry.hx", 'return "[" + title + "]";', "final first:String = Jar.first([title]);\n\t\treturn first;")

                def fix_null() -> None:
                    write(source / "Jar.hx", NULL_JAR.replace("return first(texts);", 'return first(texts) ?? "";'))
                    replace(source / "Pantry.hx", "final first:String = Jar.first([title]);\n\t\treturn first;", 'return "[" + Jar.text([title]) + "]";')

                self.step(session, "a null in a new file and in a file that the server has typed before", add_null, fails=True, checked=True)
                self.step(session, "both nulls handled", fix_null)

                wrong_session = self.session_root()

                def break_plan_folder() -> None:
                    # The server's typing compile can no longer write its plan, so it fails with an error that the source does
                    # not have; a direct compile writes its plan in a new temporary directory and passes.
                    (wrong_session / "typing").chmod(0o500)
                    # A space before the comment, outside it: wphx dev compiles the save (a comment's text alone it would not).
                    replace(source / "Pantry.hx", "// note 0", " // note 1")

                self.step(session, "the server reports a typing error the source does not have", break_plan_folder, dropped="WPHX2104", wrong=True, unchanged=True)
                # wphx dev could not remove that read-only folder with the dropped server's directory; that is the test's doing.
                (wrong_session / "typing").chmod(0o700)
                shutil.rmtree(wrong_session, ignore_errors=True)
                self.step(session, "a space on a new compile server", lambda: replace(source / "Pantry.hx", "// note 1", " // note 2"), fresh=REQUEST_KINDS, new_server=True, unchanged=True)

                def break_working_directory() -> None:
                    # The typing request then writes no plan, as if the project had no plugin.
                    remove_working_directory(self.typing_port(), self.scratch, self.dev / ".haxerc")
                    replace(source / "Pantry.hx", "// note 2", " // note 3")

                self.step(session, "the server's working directory removed, then a space", break_working_directory, dropped="WPHX2104", unchanged=True)
                self.step(session, "a space on another new compile server", lambda: replace(source / "Pantry.hx", "// note 3", " // note 4"), fresh=REQUEST_KINDS, new_server=True, unchanged=True)

                with_plugin = (source / "Site.hx").read_text(encoding="utf-8")

                def break_and_remove_plugin() -> None:
                    # The direct compile agrees that there is no plugin, but the server never showed that it compiled: it
                    # must be dropped too, or a later type error would publish as a success.
                    remove_working_directory(self.typing_port(), self.scratch, self.dev / ".haxerc")
                    write(source / "Site.hx", NO_PLUGIN_SITE)

                self.step(
                    session, "the server's working directory and WordPress.plugin removed in one save", break_and_remove_plugin, dropped="WPHX2100", archive=PROJECT_ZIP
                )
                self.step(session, "WordPress.plugin restored, on a new compile server", lambda: write(source / "Site.hx", with_plugin), fresh=REQUEST_KINDS, new_server=True)

                def remove_session() -> None:
                    shutil.rmtree(self.session_root())
                    replace(source / "Pantry.hx", "// note 4", " // note 5")

                self.step(session, "the server's private directory removed, then a space", remove_session, dropped="WPHX2100", unchanged=True)
                self.step(session, "a space on a fourth compile server", lambda: replace(source / "Pantry.hx", "// note 5", " // note 6"), fresh=REQUEST_KINDS, new_server=True, unchanged=True)

                started = len(session.events)

                def stop_then_edit() -> None:
                    self.stop_server()
                    # wphx dev reports the exit (WPHX2100) before the edit, so the rebuild starts a new server.
                    session.wait_for(
                        lambda value: value.get("event") == "diagnostic" and value["payload"].get("diagnostic", {}).get("code") == "WPHX2100", started
                    )
                    replace(source / "Pantry.hx", "// note 6", " // note 7")

                self.step(session, "a space after the compile server stopped", stop_then_edit, fresh=REQUEST_KINDS, new_server=True, unchanged=True)
        finally:
            # A request names the directory as written (/var/...) and as its working directory (/private/var/... on macOS).
            directories = sorted(
                {
                    os.path.realpath(found)
                    for found in re.findall(r"(/[^,\]\s]*/wordpresshx-compile-server-[^/,\]\s]+)/", self.log.read_text(errors="replace"))
                }
            )
            status = session.stop()
            problems = []
            if status != 130:
                problems.append(f"wphx dev exited {status} after SIGINT, expected 130")
            servers = 1 if part == 1 else 6
            if len(directories) != servers:
                problems.append(f"expected the private directories of {servers} servers, found {directories}")
            left = [directory for directory in directories if Path(directory).exists()]
            if left:
                problems.append(f"private directories still there after shutdown: {left}")
            self.check("Ctrl-C stops wphx dev and no private directory remains", problems)


def main() -> None:
    parser = argparse.ArgumentParser(description="Check that wphx dev builds what a cold wphx build builds.")
    parser.add_argument("--part", type=int, choices=PARTS, help="run only this part of the steps")
    parser.add_argument("wphx", nargs="?")
    arguments = parser.parse_args()
    # wphx runs in the test's projects, so a path relative to the current directory is made absolute.
    argument = arguments.wphx
    executable = (
        ["node", str(PACKAGE / "build/wphx.js")]
        if argument is None
        else [str(Path(argument).resolve()) if os.sep in argument else argument]
    )
    temporary_parent = Path(os.environ.get("TMPDIR", "/tmp")).resolve()
    failures: list[str] = []
    for part in PARTS if arguments.part is None else (arguments.part,):
        print(f"part {part}", flush=True)
        with tempfile.TemporaryDirectory(prefix="wordpresshx-warm-server-", dir=temporary_parent) as directory:
            checks = Checks(executable, Path(directory).resolve())
            checks.run(part)
        failures += checks.failures
    if failures:
        raise SystemExit("warm compile server checks failed:\n" + "\n".join(failures))
    print("warm compile server checks passed")


if __name__ == "__main__":
    main()
