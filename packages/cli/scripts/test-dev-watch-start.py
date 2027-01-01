#!/usr/bin/env python3
"""Check that `wphx dev` builds a save made while its file watcher is not yet reporting events.

Run it after `npm --prefix packages/cli run build`:

    python3 packages/cli/scripts/test-dev-watch-start.py [<wphx executable>]

The default executable is packages/cli/build/wphx.js, run with node. CI runs
this script in the dev-saves lane of the haxe job and in the node-range job.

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
its events for the next 5 s. The module also records each subscription made
or closed in a log, so the test knows that it took effect. Expected results,
written by hand, in one session:

1. A comment saved 2.5 s after `watch-ready`, inside that gap if `wphx dev`
   said `watch-ready` before its subscriptions reported events: exactly one
   `change-detected` that names the file, one `rebuild-scheduled`, and a
   `build-published`.
2. An empty directory made in the source folder: `wphx dev` subscribes to it
   (the log names it), which starts a new gap. A comment saved right after
   that subscription, inside that gap: exactly one `change-detected` that
   names the file, one `rebuild-scheduled`, and a `build-published`.
3. That directory removed: `wphx dev` closes its subscription (the log names
   it), which starts a new gap. A comment saved right after that, inside the
   gap: built once, as above.
4. Ctrl-C stops `wphx dev` (exit 130) and leaves no directory of its
   event check (`wordpresshx-watch-probe-*`) in its temporary directory.

Two more sessions cover the check's other ends:

5. A module drops every file event, including the check's own. After
   500 writes (about 10 s), `wphx dev`
   warns (`WPHX2100`, "could not confirm") before `watch-ready`, then goes
   on. A source edit at that instant and an asset edit 20 ms after the
   startup read returns must give one sorted change set and one rebuild.
   Ctrl-C exits 130 and leaves no check directory.
6. Ctrl-C while the first check waits out the 5 s gap: exit 130, no
   `watch-ready`, and no check directory left.

Two last sessions cover events lost or late long after watch-ready.
Node on macOS gets file events from fseventsd, which serves
every process of the machine; on a Mac at load average 30 to 40 it reported
single writes into a directory watched for minutes 1.6 to 19.5 s late, or not
within 60 s. `wphx dev` therefore also compares the file times of its inputs
every half second (WatchGraph.checkTimes). That check also finds the saves of
cases 1 to 3 when the event check's re-read does not, so those cases show
that such a save is built once, not which of the two found it; case 6 shows
that `watch-ready` waits for the event check.

7. A module that drops every event of the source folder, as if fseventsd
   never delivered them: a comment saved there long after `watch-ready` is
   still built once, as in 1.
8. In the same session, a new folder in the source folder and, once `wphx
   dev` subscribed to it, a new module in it: a `change-detected` that names
   the module, then `build-published`.
9. The module also refuses to watch the private probe directory. The warning
   must not report a change to wordpress-hx.json. A comment saved long after
   `watch-ready` is built once, as in 1. The module reports the save's event, late, as
   fseventsd does under load, in the same turn as an event about a file that
   does not exist: the `change-detected` of that file does not name the
   saved one.
"""

from __future__ import annotations

import json
import os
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
SLUG = "watch-start"
SOURCE = Path("src/watch/start")
EDITED = str(SOURCE / "Kitchen.hx")
GAP_MS = 5000
SAVE_AFTER_READY_S = 2.5
# Far longer than the gap and a comment-only build; a lost save never arrives.
EVENT_TIMEOUT_S = 60.0
# Case 9: a file that does not exist, whose late event comes with Kitchen.hx's.
SENTINEL = "Sentinel.hx"
# Case 8: a module in a new folder of the source folder.
FRESH = str(SOURCE / "fresh" / "Fresh.hx")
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

# A stand-in for macOS FSEvents with a long restart gap (__GAP_MS__), or one that never reports an event of the
# directories whose path contains __MUTE__. For those directories it reports, late, the event that a line
# "<directory relative to the project>\t<file name>" of the file __REQUESTS__ asks for, then logs "delivered <file name>". `wphx` imports `fs` as
# a namespace, so the wrapper must be
# synchronised into the ESM view of the builtin module. NODE_OPTIONS is removed again, so that the processes that
# wphx dev starts (Haxe through the Lix shim, PHP) run unchanged.
PRELOAD = """import fs from "node:fs";
import { syncBuiltinESMExports } from "node:module";

const gapMs = __GAP_MS__;
const mute = __MUTE__;
const refuse = __REFUSE__;
const startupBurst = __STARTUP_BURST__;
if (startupBurst) {
  // Make the first save visible to the synchronous read immediately after watch-ready.
  // An external writer waiting on the pipe could miss that read.
  const write = process.stdout.write.bind(process.stdout);
  process.stdout.write = (chunk, ...args) => {
    if (typeof chunk === "string" && chunk.startsWith("{") && JSON.parse(chunk).event === "watch-ready") {
      fs.appendFileSync("src/watch/start/Kitchen.hx", "\\n// startup burst\\n");
      // Start the 20 ms gap after that read returns. Otherwise a slow read lets the
      // second timer expire before even an immediate flush can run.
      queueMicrotask(() => setTimeout(() => fs.appendFileSync("assets/brand.txt", "burst asset\\n"), 20));
    }
    return write(chunk, ...args);
  };
}
const requests = __REQUESTS__;
const muted = new Map();
setInterval(() => {
  let lines;
  try {
    lines = fs.readFileSync(requests, "utf8").split("\\n").filter((line) => line.length > 0);
    fs.rmSync(requests);
  } catch {
    return;
  }
  for (const line of lines) {
    const [directory, name] = line.split("\\t");
    for (const [target, callback] of muted) {
      if (target.endsWith("/" + directory)) {
        callback("change", name);
        fs.appendFileSync(log, "delivered " + name + "\\n");
      }
    }
  }
}, 50).unref();
const log = __LOG__;
const realWatch = fs.watch;
let deafUntil = 0;
fs.watch = function (target, options, listener) {
  if (refuse && String(target).includes(refuse)) throw new Error("cannot watch the probe directory");
  deafUntil = performance.now() + gapMs;
  fs.appendFileSync(log, "watch " + String(target) + "\\n");
  const callback = typeof options === "function" ? options : listener;
  const dropped = startupBurst || (mute !== "" && String(target).includes(mute));
  if (dropped) {
    muted.set(String(target), callback);
  }
  const filtered = (...values) => {
    if (!dropped && performance.now() >= deafUntil) {
      callback(...values);
    }
  };
  const watcher = typeof options === "function" ? realWatch.call(fs, target, filtered) : realWatch.call(fs, target, options, filtered);
  // Closing a subscription restarts the stream too (on macOS before close returns, without a gap; here with one).
  const close = watcher.close.bind(watcher);
  watcher.close = () => {
    deafUntil = performance.now() + gapMs;
    fs.appendFileSync(log, "close " + String(target) + "\\n");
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
        requests = scratch / "late-events.txt"
        session_temporary = scratch / "session-tmp"
        session_temporary.mkdir()

        def environment(gap_ms: int, mute: str, *, refuse: str = "", startup_burst: bool = False) -> dict[str, str]:
            """The startup burst drops all events. Other sessions mute only matching directories after the gap."""
            log.write_text("", encoding="utf-8")
            preload = scratch / f"watch-{gap_ms}-{bool(mute)}.mjs"
            preload.write_text(
                PRELOAD.replace("__GAP_MS__", str(gap_ms))
                .replace("__MUTE__", json.dumps(mute))
                .replace("__REFUSE__", json.dumps(refuse))
                .replace("__STARTUP_BURST__", json.dumps(startup_burst))
                .replace("__REQUESTS__", json.dumps(str(requests)))
                .replace("__LOG__", json.dumps(str(log))),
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
            return len([line for line in log.read_text(encoding="utf-8").splitlines() if line.startswith("watch ")])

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

        def folder_subscription(action: str) -> None:
            """Wait until wphx dev has subscribed to the extra folder (`watch`) or closed that subscription (`close`).

            Its file event (change-detected, then stage-skipped) is not awaited: a watcher that lost it, as fseventsd under
            load does, leaves wphx dev to find the folder by its file-time check, which reports nothing for a folder that
            holds no input."""
            line = f"{action} {project / SOURCE / 'extra'}"
            deadline = time.monotonic() + EVENT_TIMEOUT_S
            while line not in log.read_text(encoding="utf-8").splitlines():
                if time.monotonic() > deadline or session.process.poll() is not None:
                    raise SystemExit(f"wphx dev did not {action} its subscription of the extra folder within {EVENT_TIMEOUT_S:.0f} s")
                time.sleep(0.05)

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

            (project / SOURCE / "extra").mkdir()
            folder_subscription("watch")
            built_once("a save right after a new subscription, before events flow again, is built once", save("2"))

            (project / SOURCE / "extra").rmdir()
            folder_subscription("close")
            built_once("a save right after a subscription was closed, before events flow again, is built once", save("3"))
        finally:
            stopped("Ctrl-C stops wphx dev and removes its event check directory", session)

        def warned_before_ready(name: str) -> int:
            ready = session.wait_for(lambda value: value.get("event") == "watch-ready", 0, EVENT_TIMEOUT_S * 5)
            warned = [
                value
                for value in session.events[:ready]
                if value.get("event") == "diagnostic"
                and value.get("payload", {}).get("diagnostic", {}).get("code") == "WPHX2100"
                and "could not confirm" in str(value.get("payload", {}).get("diagnostic", {}).get("message", ""))
            ]
            check(name, [] if len(warned) == 1 else [f"expected one WPHX2100 warning, got {warned}"])
            return ready

        warm.write(project / "assets/brand.txt", "initial asset\n")
        session = warm.Session(executable, project, environment(0, "", startup_burst=True))
        try:
            ready = warned_before_ready("a check that never sees an event warns before watch-ready")
            outcome = session.settle(ready + 1)
            burst = session.events[ready + 1 : outcome + 1]
            changes = [value["payload"]["changedPaths"] for value in burst if value["event"] == "change-detected"]
            check("the first burst includes both saves in order", [] if changes == [["assets/brand.txt", EDITED]] else [f"got {changes}"])
            builds = [value["event"] for value in burst if value["event"] in ("rebuild-scheduled", "build-published", "build-retained")]
            check("a burst across the startup read is built once", [] if builds == ["rebuild-scheduled", "build-published"] else [f"got {builds}"])
        finally:
            stopped("then Ctrl-C stops wphx dev and removes its event check directory", session)

        session = warm.Session(executable, project, environment(GAP_MS, ""))
        try:
            session.wait_for(lambda value: value.get("event") == "build-published", 0, EVENT_TIMEOUT_S * 5)
        finally:
            stopped("Ctrl-C during the first check stops wphx dev and removes its event check directory", session)
        if any(value.get("event") == "watch-ready" for value in session.events):
            check("no watch-ready after a Ctrl-C during the first check", ["wphx dev reported watch-ready"])

        session = warm.Session(executable, project, environment(0, str(SOURCE)))
        try:
            session.wait_for(lambda value: value.get("event") == "watch-ready", 0, EVENT_TIMEOUT_S * 5)
            name = "a save whose file events never come is still built once"
            # Well after watch-ready, so that the save does not fall into a restart gap; only the source folder's
            # events are missing.
            time.sleep(SAVE_AFTER_READY_S)
            started = time.monotonic()
            before = save("4")
            index = detected(before)
            if index is None:
                check(name, [f"no change-detected named {EDITED} within {EVENT_TIMEOUT_S:.0f} s: the save was lost"])
            else:
                print(f"  change-detected {session.arrivals[index] - started:.1f} s after the save", flush=True)
                built_once(name, before)

            # A new folder inside the source folder, then a new module in it: no event reports either. The module is
            # written once wphx dev has subscribed to the folder, which it found by the folder's time alone; the
            # module then changes no time that wphx dev checked before.
            name = "a new module in a new folder, whose file events never come, is built"
            fresh = project / SOURCE / "fresh"
            fresh.mkdir()
            line = f"watch {fresh}"
            deadline = time.monotonic() + EVENT_TIMEOUT_S
            while line not in log.read_text(encoding="utf-8").splitlines():
                if time.monotonic() > deadline or session.process.poll() is not None:
                    raise SystemExit(f"wphx dev did not subscribe to {fresh.name} within {EVENT_TIMEOUT_S:.0f} s")
                time.sleep(0.05)
            before = len(session.events)
            warm.write(fresh / "Fresh.hx", "package watch.start.fresh;\n\nfinal class Fresh {}\n")
            try:
                found = session.wait_for(
                    lambda value: value.get("event") == "change-detected" and FRESH in value.get("payload", {}).get("changedPaths", []),
                    before,
                    EVENT_TIMEOUT_S,
                )
            except SystemExit:
                if session.process.poll() is not None:
                    raise
                check(name, [f"no change-detected named {FRESH} within {EVENT_TIMEOUT_S:.0f} s"])
            else:
                outcome = session.settle(found)
                check(name, [] if session.events[outcome].get("event") == "build-published" else [f"expected build-published, got {session.events[outcome]}"])
        finally:
            stopped("then Ctrl-C stops wphx dev and removes its event check directory", session)
        shutil.rmtree(project / SOURCE / "fresh", ignore_errors=True)

        session = warm.Session(executable, project, environment(0, str(SOURCE), refuse=PROBE_PREFIX))
        try:
            ready = warned_before_ready("an unwatchable probe warns before watch-ready")
            time.sleep(SAVE_AFTER_READY_S)
            name = "a save whose file event comes late is built once"
            before = save("5")
            index = detected(before)
            if index is None:
                check(name, [f"no change-detected named {EDITED} within {EVENT_TIMEOUT_S:.0f} s"])
            else:
                # Only Kitchen.hx changed. A probe warning used to schedule a configuration change
                # that could also start a rebuild in the middle of a burst of saves.
                spurious = [
                    value
                    for value in session.events[ready + 1 : index + 1]
                    if value["event"] == "change-detected" and "wordpress-hx.json" in value["payload"]["changedPaths"]
                ]
                check("an unconfirmed probe does not invent a configuration edit", [f"unexpected change: {value}" for value in spurious])
                built_once(name, before)
                # Now the stand-in reports the save's event, as fseventsd does seconds late under load, together with an
                # event about a file that does not exist. Both reach wphx dev in the same turn, so the second one's
                # change-detected would also name Kitchen.hx unless that event is dropped as old news.
                # Renamed into place: the stand-in reads and removes the file as soon as it exists.
                partial = requests.with_name(requests.name + ".partial")
                partial.write_text(f"{SOURCE.as_posix()}\t{kitchen.name}\n{SOURCE.as_posix()}\t{SENTINEL}\n", encoding="utf-8")
                os.replace(partial, requests)
                after = len(session.events)
                sentinel = str(SOURCE / SENTINEL)
                try:
                    reported = session.wait_for(
                        lambda value: value.get("event") == "change-detected" and sentinel in value.get("payload", {}).get("changedPaths", []),
                        after,
                        EVENT_TIMEOUT_S,
                    )
                except SystemExit:
                    if session.process.poll() is not None:
                        raise
                    check("the late event of a save that was already built is not reported again", [f"no change-detected named {sentinel}"])
                else:
                    again = [
                        value
                        for value in session.events[after : reported + 1]
                        if value.get("event") == "change-detected" and EDITED in value.get("payload", {}).get("changedPaths", [])
                    ]
                    check(
                        "the late event of a save that was already built is not reported again",
                        [] if not again else [f"reported again: {again}"],
                    )
        finally:
            stopped("then Ctrl-C stops wphx dev and removes its event check directory", session)
    if failures:
        raise SystemExit("watch start checks failed:\n" + "\n".join(failures))
    print("watch start checks passed")


if __name__ == "__main__":
    main()
