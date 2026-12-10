#!/usr/bin/env python3
"""Check that `wphx dev` builds a save made while its file watcher is not yet reporting events.

Run it after `npm --prefix packages/cli run build`:

    python3 packages/cli/scripts/test-dev-watch-start.py [<wphx executable>]

The default executable is packages/cli/build/wphx.js, run with node. CI runs
this script through test-haxe-client.py, in the editor-dev lane of the haxe
job and in the node-range job.

On macOS, Node's `fs.watch` watches directories through one FSEvents stream
per process. Each new subscription makes libuv stop that stream and start a
new one on another thread, after `fs.watch` has returned. Until the new stream
runs, no subscription reports anything, and an event raised in that time is
lost, not delayed. The gap is usually a few milliseconds (up to about 70 ms
measured on a loaded 12-core Mac), but it has no upper bound: under heavy load
a save about 1 s after `watch-ready` was lost. `wphx dev` must therefore not rely on how long the gap
lasts. Before it says `watch-ready`, and whenever it changes its subscriptions
later, it must see its own subscriptions report an event, then read its inputs
again.

The test makes that gap long and certain on every system. It starts `wphx dev`
with a Node `--import` module that wraps `fs.watch` as macOS behaves, with a
longer gap: each subscription made or closed makes every subscription drop
its events for the next 5 s. The module also records each subscription in a log, so the test
knows that it took effect. Expected results, written by hand, in one session:

1. A comment saved 2.5 s after `watch-ready`, inside that gap if `wphx dev`
   said `watch-ready` before its subscriptions reported events: exactly one
   `change-detected` that names the file, one `rebuild-scheduled`, and a
   `build-published`.
2. An empty directory made in the source folder: `wphx dev` subscribes to it
   (the log grows), which starts a new gap. A comment saved right after the
   directory's `change-detected` event, inside that gap: exactly one
   `change-detected` that names the file, one `rebuild-scheduled`, and a
   `build-published`.
3. That directory removed: `wphx dev` closes its subscription, which starts
   a new gap. A comment saved right after the removal's `change-detected`
   event, inside that gap: built once, as above.
4. Ctrl-C stops `wphx dev` (exit 130) and leaves no directory of its
   event check (`wordpresshx-watch-probe-*`) in its temporary directory.

Two more sessions cover the check's other ends:

5. A module that drops every event of the check's own directory, so that
   the check never sees one: after 500 writes (about 10 s), `wphx dev`
   warns (`WPHX2100`, "could not confirm") before `watch-ready`, then goes
   on; Ctrl-C exits 130 and leaves no check directory.
6. Ctrl-C while the first check waits out the 5 s gap: exit 130, no
   `watch-ready`, and no check directory left.
"""

from __future__ import annotations

import json
import os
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
SLUG = "watch-start"
SOURCE = Path("src/watch/start")
EDITED = str(SOURCE / "Kitchen.hx")
GAP_MS = 5000
SAVE_AFTER_READY_S = 2.5
# Far longer than the gap and a comment-only build; a lost save never arrives.
EVENT_TIMEOUT_S = 60.0
# The directory in which wphx dev checks that its subscriptions report events (WatchGraph).
PROBE_PREFIX = "wordpresshx-watch-probe-"

SITE = """package watch.start;

import wordpresshx.WordPress;

final class Site {
\tpublic static final definition = WordPress.plugin({hooks: [Hook.filter(Hooks.theTitle, Kitchen.label)]});
}
"""

KITCHEN = """package watch.start;

// note 0
final class Kitchen {
\tpublic static function label(title:String):String {
\t\treturn "[" + title + "]";
\t}
}
"""

# A stand-in for macOS FSEvents with a long restart gap (__GAP_MS__), or one that never reports an event of the check's
# own directory (__MUTE__). `wphx` imports `fs` as a namespace, so the wrapper must be
# synchronised into the ESM view of the builtin module. NODE_OPTIONS is removed again, so that the processes that
# wphx dev starts (Haxe through the Lix shim, PHP) run unchanged.
PRELOAD = """import fs from "node:fs";
import { syncBuiltinESMExports } from "node:module";

const gapMs = __GAP_MS__;
const mute = __MUTE__;
const log = __LOG__;
const realWatch = fs.watch;
let deafUntil = 0;
fs.watch = function (target, options, listener) {
  deafUntil = performance.now() + gapMs;
  fs.appendFileSync(log, String(target) + "\\n");
  const callback = typeof options === "function" ? options : listener;
  const muted = mute !== "" && String(target).includes(mute);
  const filtered = (...values) => {
    if (!muted && performance.now() >= deafUntil) {
      callback(...values);
    }
  };
  const watcher = typeof options === "function" ? realWatch.call(fs, target, filtered) : realWatch.call(fs, target, options, filtered);
  // Closing a subscription restarts the stream too (on macOS before close returns, without a gap; here with one).
  const close = watcher.close.bind(watcher);
  watcher.close = () => {
    deafUntil = performance.now() + gapMs;
    close();
  };
  return watcher;
};
syncBuiltinESMExports();
delete process.env.NODE_OPTIONS;
"""


def main() -> None:
    executable = [sys.argv[1]] if len(sys.argv) > 1 else ["node", str(PACKAGE / "build/wphx.js")]
    temporary_parent = Path(os.environ.get("TMPDIR", "/tmp")).resolve()
    failures: list[str] = []

    def check(name: str, problems: list[str]) -> None:
        if problems:
            failures.append(name + ": " + "; ".join(problems))
            print(f"✗ {name}\n  " + "\n  ".join(problems), flush=True)
        else:
            print(f"✓ {name}", flush=True)

    with tempfile.TemporaryDirectory(prefix="wordpresshx-dev-watch-start-", dir=temporary_parent) as directory:
        scratch = Path(directory).resolve()
        (scratch / "dev").mkdir()
        created = subprocess.run(
            executable + ["new", "plugin", SLUG, "--project", str(scratch / "dev")], text=True, capture_output=True, check=False
        )
        if created.returncode != 0:
            raise SystemExit("wphx new plugin failed:\n" + created.stdout + created.stderr)
        project = scratch / "dev" / SLUG
        warm.write(project / SOURCE / "Site.hx", SITE)
        warm.write(project / SOURCE / "Kitchen.hx", KITCHEN)
        kitchen = project / SOURCE / "Kitchen.hx"
        log = scratch / "subscriptions.log"
        session_temporary = scratch / "session-tmp"
        session_temporary.mkdir()

        def environment(gap_ms: int, mute: str) -> dict[str, str]:
            """The environment of a wphx dev session whose fs.watch has a gap of `gap_ms` and mutes directories naming `mute`."""
            log.write_text("", encoding="utf-8")
            preload = scratch / f"watch-{gap_ms}-{bool(mute)}.mjs"
            preload.write_text(
                PRELOAD.replace("__GAP_MS__", str(gap_ms)).replace("__MUTE__", json.dumps(mute)).replace("__LOG__", json.dumps(str(log))),
                encoding="utf-8",
            )
            values = dict(os.environ)
            values["NODE_OPTIONS"] = "--import=" + preload.as_uri()
            for name in ("TMPDIR", "TMP", "TEMP"):
                values[name] = str(session_temporary)
            return values

        def stopped(name: str, session: warm.Session) -> None:
            """Ctrl-C: exit 130, and no check directory left."""
            status = session.stop()
            leftovers = sorted(path.name for path in session_temporary.iterdir() if path.name.startswith(PROBE_PREFIX))
            problems = [] if status == 130 else [f"wphx dev exited {status}"]
            if leftovers:
                problems.append(f"left in its temporary directory: {leftovers}")
            check(name, problems)

        def subscriptions() -> int:
            return len(log.read_text(encoding="utf-8").splitlines())

        def save(note: str) -> int:
            """Write Kitchen.hx with the comment `// note <note>`; return the index of the next event."""
            before = len(session.events)
            warm.write(kitchen, KITCHEN.replace("// note 0", "// note " + note))
            return before

        def detected(before: int) -> int | None:
            try:
                return session.wait_for(
                    lambda value: value.get("event") == "change-detected" and EDITED in value.get("payload", {}).get("changedPaths", []),
                    before,
                    EVENT_TIMEOUT_S,
                )
            except SystemExit:
                if session.process.poll() is not None:
                    raise
                return None

        def folder_reported(before: int) -> None:
            """Wait for the change-detected event of the extra folder, which wphx dev reports after it subscribed again."""
            session.wait_for(
                lambda value: value.get("event") == "change-detected"
                and any(path.startswith(str(SOURCE / "extra")) for path in value.get("payload", {}).get("changedPaths", [])),
                before,
                EVENT_TIMEOUT_S,
            )

        def built_once(name: str, before: int) -> None:
            """Exactly one change-detected that names Kitchen.hx, one rebuild-scheduled, and a published build since `before`."""
            problems: list[str] = []
            index = detected(before)
            if index is None:
                check(name, [f"no change-detected named {EDITED} within {EVENT_TIMEOUT_S:.0f} s: the save was lost"])
                # Save again now that events flow, so that the next case starts from a built source.
                index = detected(save("again-" + str(len(session.events))))
                if index is None:
                    raise SystemExit("a save made long after the gap was not built either")
                session.settle(index)
                return
            outcome = session.settle(index)
            events = session.events[before : outcome + 1]
            naming = [value for value in events if value.get("event") == "change-detected" and EDITED in value.get("payload", {}).get("changedPaths", [])]
            rebuilds = [value for value in events if value.get("event") == "rebuild-scheduled"]
            if len(naming) != 1:
                problems.append(f"expected one change-detected naming {EDITED}, got {len(naming)}")
            if len(rebuilds) != 1:
                problems.append(f"expected one rebuild-scheduled, got {len(rebuilds)}")
            if session.events[outcome].get("event") != "build-published":
                problems.append(f"expected build-published, got {session.events[outcome].get('event')}")
            check(name, problems)

        session = warm.Session(executable, project, environment(GAP_MS, ""))
        try:
            session.wait_for(lambda value: value.get("event") == "watch-ready", 0, EVENT_TIMEOUT_S * 5)
            if subscriptions() == 0:
                raise SystemExit("the fs.watch wrapper saw no subscription: the test would not exercise the gap")
            time.sleep(SAVE_AFTER_READY_S)
            built_once(f"a save {SAVE_AFTER_READY_S} s after watch-ready, before events flow, is built once", save("1"))

            subscribed = subscriptions()
            before = len(session.events)
            (project / SOURCE / "extra").mkdir()
            folder_reported(before)
            if subscriptions() == subscribed:
                raise SystemExit("wphx dev did not subscribe to the new directory: the test would not exercise the gap")
            built_once("a save right after a new subscription, before events flow again, is built once", save("2"))

            before = len(session.events)
            (project / SOURCE / "extra").rmdir()
            folder_reported(before)
            built_once("a save right after a subscription was closed, before events flow again, is built once", save("3"))
        finally:
            stopped("Ctrl-C stops wphx dev and removes its event check directory", session)

        session = warm.Session(executable, project, environment(0, PROBE_PREFIX))
        try:
            ready = session.wait_for(lambda value: value.get("event") == "watch-ready", 0, EVENT_TIMEOUT_S * 5)
            warned = [
                value
                for value in session.events[:ready]
                if value.get("event") == "diagnostic"
                and value.get("payload", {}).get("diagnostic", {}).get("code") == "WPHX2100"
                and "could not confirm" in str(value.get("payload", {}).get("diagnostic", {}).get("message", ""))
            ]
            check("a check that never sees an event warns before watch-ready", [] if len(warned) == 1 else [f"expected one WPHX2100 warning, got {warned}"])
        finally:
            stopped("then Ctrl-C stops wphx dev and removes its event check directory", session)

        session = warm.Session(executable, project, environment(GAP_MS, ""))
        try:
            session.wait_for(lambda value: value.get("event") == "build-published", 0, EVENT_TIMEOUT_S * 5)
        finally:
            stopped("Ctrl-C during the first check stops wphx dev and removes its event check directory", session)
        if any(value.get("event") == "watch-ready" for value in session.events):
            check("no watch-ready after a Ctrl-C during the first check", ["wphx dev reported watch-ready"])
    if failures:
        raise SystemExit("watch start checks failed:\n" + "\n".join(failures))
    print("watch start checks passed")


if __name__ == "__main__":
    main()
