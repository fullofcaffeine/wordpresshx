#!/usr/bin/env python3
"""Check that a background PHP quality gate that runs out of time gives no verdict and runs again after the next build.

Run it after `npm --prefix packages/cli run build`:

    python3 packages/cli/scripts/test-dev-php-quality-timeout.py [<wphx executable>]

The default executable is packages/cli/build/wphx.js, run with node. CI runs
it in the editor-dev lane of the haxe job; it takes about three minutes,
because the gate's time limit is 120 s. At the end it runs
test-dev-shutdown.py, which CI runs only through this script.

`wphx dev` runs the full PHP quality gate after it publishes (see
test-dev-php-quality.py, whose `php` wrapper and seeds this test uses). A gate
that runs past its 120 s limit is stopped. That is not a finding about the
PHP: `wphx dev` prints WPHX3402 as a warning, stores no receipt, repeats no
WPHX3400, and runs the gate again after the next build. With `seed-slow`
holding 200, the formatter that run.php starts waits 200 s, so the limit
stops the run inside run.php. The expected outcomes, written by hand:

1. the first build publishes; its gate is stopped after 120 s: one WPHX3402
   warning that says it did not finish within 120 s, no WPHX3400, no receipt,
   the gate's process is gone and no temporary file of it is left;
2. without the seed, a comment save publishes nothing (unchanged), runs the
   gate again, which passes (WPHX3401) and stores the receipt.
"""

from __future__ import annotations

import os
import subprocess
import sys
import tempfile
from importlib import import_module
from pathlib import Path

SCRIPT_DIRECTORY = Path(__file__).resolve().parent
sys.path.insert(0, str(SCRIPT_DIRECTORY))
quality = import_module("test-dev-php-quality")
warm = quality.warm


def main() -> None:
    # wphx runs in the test's projects, so a path relative to the current directory is made absolute.
    argument = sys.argv[1] if len(sys.argv) > 1 else None
    executable = ["node", str(quality.PACKAGE / "build/wphx.js")] if argument is None else [str(Path(argument).resolve()) if os.sep in argument else argument]
    temporary_parent = Path(os.environ.get("TMPDIR", "/tmp")).resolve()
    failures: list[str] = []

    def check(name: str, problems: list[str]) -> None:
        if problems:
            failures.append(name + ": " + "; ".join(problems))
            print(f"✗ {name}\n  " + "\n  ".join(problems), flush=True)
        else:
            print(f"✓ {name}", flush=True)

    with tempfile.TemporaryDirectory(prefix="wordpresshx-dev-quality-timeout-", dir=temporary_parent) as directory:
        scratch = Path(directory).resolve()
        log = scratch / "php-calls.log"
        log.touch()
        seeds = scratch / "seeds"
        seeds.mkdir()
        temporary = scratch / "tmp"
        temporary.mkdir()
        environment = {
            **os.environ,
            "TMPDIR": str(temporary),
            "PATH": str(quality.php_wrapper(scratch / "tools", log, seeds)) + os.pathsep + os.environ.get("PATH", ""),
        }
        project = quality.make_project(executable, scratch, environment)
        (seeds / "seed-slow").write_text("200\n")
        log.write_text("")
        session = warm.Session(executable, project, environment)
        try:
            ready = session.wait_for(lambda value: value.get("event") == "watch-ready", 0)
            problems = [] if any(value.get("event") == "build-published" for value in session.events[:ready]) else ["the first build did not publish"]
            if not quality.wait_until(lambda: len(quality.calls(log, "phpcbf waiting")) > 0, 180):
                raise SystemExit("the gate did not reach the formatter")
            started = quality.calls(log, "gate start")[-1].split()
            pid, stage_root = int(started[2]), Path(started[3]).parent
            verdict = quality.gate_verdict(session, ready, ("WPHX3402", "WPHX3401", "WPHX3400"), timeout=240)
            if verdict.get("code") != "WPHX3402" or verdict.get("severity") != "warning" or "did not finish within 120 s" not in str(verdict.get("message")):
                problems.append(f"expected a WPHX3402 warning about the time limit, got {verdict}")
            if quality.diagnostics(session, "WPHX3400", 0):
                problems.append("the stopped gate reported a finding")
            if (project / quality.RECEIPT).exists():
                problems.append("a receipt was stored without a verdict")
            if not quality.wait_until(lambda: not quality.alive(pid), 15):
                problems.append("the stopped gate's process is still running")
            if not quality.wait_until(lambda: not stage_root.exists() and not quality.leftovers(temporary), 15):
                problems.append(f"the stopped gate left temporary files: {quality.leftovers(temporary)}")
            check("a gate past its time limit gives no verdict, stores nothing, and leaves nothing", problems)

            (seeds / "seed-slow").unlink()
            gates = len(quality.calls(log, "gate start"))
            before = len(session.events)
            text = (project / quality.SOURCE / "Kitchen.hx").read_text()
            (project / quality.SOURCE / "Kitchen.hx").write_text(text.replace("// note 0", "// note 1"))
            outcome = session.settle(before)
            problems = [] if quality.payload(session.events[outcome]).get("reason") == "unchanged" else ["the comment save published"]
            verdict = quality.gate_verdict(session, outcome)
            if len(quality.calls(log, "gate start")) != gates + 1:
                problems.append("the gate was not run again")
            if verdict.get("code") != "WPHX3401":
                problems.append(f"the gate run again did not pass: {verdict}")
            if not (project / quality.RECEIPT).is_file():
                problems.append("no receipt after the passing run")
            check("the next build runs the gate again, which passes and stores the receipt", problems)
        finally:
            status = session.stop()
            check("Ctrl-C stops wphx dev", [] if status == 130 else [f"wphx dev exited {status}"])
    # CI runs the shutdown check through this script, in the same lane; it runs whatever the checks above found.
    shutdown = subprocess.run([sys.executable, str(SCRIPT_DIRECTORY / "test-dev-shutdown.py"), *sys.argv[1:2]], check=False)
    if failures:
        raise SystemExit("dev PHP quality timeout checks failed:\n" + "\n".join(failures))
    print("dev PHP quality timeout checks passed")
    if shutdown.returncode != 0:
        raise SystemExit("shutdown checks failed (test-dev-shutdown.py, above)")


if __name__ == "__main__":
    main()
