#!/usr/bin/env python3
"""Check the PHP quality gate's time limit: a gate that runs out of time gives no verdict and says how to allow more.

Run it after `npm --prefix packages/cli run build`:

    python3 packages/cli/scripts/test-dev-php-quality-timeout.py [<wphx executable>]

The default executable is packages/cli/build/wphx.js, run with node. CI runs
it in the editor-dev lane of the haxe job; it takes about three minutes. At the
end it runs test-dev-shutdown.py, which CI runs only through this script.

The gate may run for WPHX_PHP_QUALITY_TIMEOUT seconds (600 when it is not
set). A gate that runs past the limit is stopped. That is not a finding about
the PHP, so wphx reports WPHX3402, not WPHX3400, and stores no receipt; the
message names the limit and the variable. `wphx dev` prints it as a warning
and runs the gate again after the next build; `wphx build` fails with it and
publishes nothing. This test uses the `php` wrapper and seeds of
test-dev-php-quality.py: with `seed-slow` holding 120, the formatter that
run.php starts waits 120 s, so the limit stops the run inside run.php. A
first `wphx build` fills the project's PHPStan cache (then its receipt is
deleted), so that the gate without the seed ends well inside the limit. The
expected outcomes, written by hand:

1. `wphx dev` with the variable at 60: the first build publishes; its gate is
   stopped after 60 s: one WPHX3402 warning that names the limit of 60 s and
   the variable, no WPHX3400, no receipt, the gate's process is gone and no
   temporary file of it is left;
2. without the seed, a comment save publishes nothing (unchanged), runs the
   gate again, which passes (WPHX3401) and stores the receipt;
3. `wphx build` of a code change with the seed and the variable at 20 exits 6
   with one WPHX3402 error that names the limit and the variable, and leaves
   the plugin as it was;
4. `wphx build` with WPHX_PHP_QUALITY_TIMEOUT=soon exits 2 with WPHX3403,
   which names the variable and the value, and leaves the plugin as it was.
"""

from __future__ import annotations

import json
import os
import signal
import subprocess
import sys
import tempfile
from importlib import import_module
from pathlib import Path

SCRIPT_DIRECTORY = Path(__file__).resolve().parent
sys.path.insert(0, str(SCRIPT_DIRECTORY))
quality = import_module("test-dev-php-quality")
warm = quality.warm

VARIABLE = "WPHX_PHP_QUALITY_TIMEOUT"
DEV_LIMIT = "60"
BUILD_LIMIT = "20"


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

    def names_limit(diagnostic: dict[str, object], limit: str) -> bool:
        remediations = " ".join(str(item) for item in diagnostic.get("remediations", []))
        return f"time limit of {limit} s" in str(diagnostic.get("message")) and f"{VARIABLE}=<seconds> (now {limit}" in remediations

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
        warmed = subprocess.run(executable + ["build"], cwd=project, env=environment, text=True, capture_output=True, check=False, timeout=900)
        if warmed.returncode != 0:
            raise SystemExit("the first wphx build failed:\n" + warmed.stdout + warmed.stderr)
        (project / quality.RECEIPT).unlink()
        (seeds / "seed-slow").write_text("120\n")
        log.write_text("")
        session = warm.Session(executable, project, {**environment, VARIABLE: DEV_LIMIT})
        try:
            ready = session.wait_for(lambda value: value.get("event") == "watch-ready", 0)
            problems = [] if any(value.get("event") == "build-published" for value in session.events[:ready]) else ["the first build did not publish"]
            if not quality.wait_until(lambda: len(quality.calls(log, "phpcbf waiting")) > 0, 180):
                raise SystemExit("the gate did not reach the formatter")
            started = quality.calls(log, "gate start")[-1].split()
            pid, stage_root = int(started[2]), Path(started[3]).parent
            verdict = quality.gate_verdict(session, ready, ("WPHX3402", "WPHX3401", "WPHX3400"), timeout=180)
            if verdict.get("code") != "WPHX3402" or verdict.get("severity") != "warning" or not names_limit(verdict, DEV_LIMIT):
                problems.append(f"expected a WPHX3402 warning that names the limit of {DEV_LIMIT} s and {VARIABLE}, got {verdict}")
            if quality.diagnostics(session, "WPHX3400", 0):
                problems.append("the stopped gate reported a finding")
            if (project / quality.RECEIPT).exists():
                problems.append("a receipt was stored without a verdict")
            if not quality.wait_until(lambda: not quality.alive(pid), 15):
                problems.append("the stopped gate's process is still running")
            if not quality.wait_until(lambda: not stage_root.exists() and not quality.leftovers(temporary), 15):
                problems.append(f"the stopped gate left temporary files: {quality.leftovers(temporary)}")
            check("wphx dev: a gate past its time limit gives no verdict, says how to allow more, stores nothing, and leaves nothing", problems)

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
            check("wphx dev: the next build runs the gate again, which passes and stores the receipt", problems)
        finally:
            status = session.stop()
            check("Ctrl-C stops wphx dev", [] if status == 130 else [f"wphx dev exited {status}"])

        def plugin_bytes() -> dict[Path, bytes]:
            return {path: path.read_bytes() for path in (project / quality.PLUGIN).rglob("*") if path.is_file()}

        def build(variables: dict[str, str]) -> tuple[int, list[dict[str, object]]]:
            done = subprocess.run(
                executable + ["build", "--json"],
                cwd=project,
                env={**environment, **variables},
                text=True,
                capture_output=True,
                check=False,
                timeout=900,
            )
            # Every event of the run, its WPHX3402 or WPHX3403 included, passes the event contract.
            problems = []
            try:
                warm.CONTRACT.validate_cli_run(
                    [json.loads(line) for line in done.stdout.splitlines()],
                    warm.EVENT_VALIDATOR,
                    exit_code=done.returncode,
                    machine_roots=(str(Path.home()), str(project)),
                )
            except (warm.CONTRACT.ContractError, json.JSONDecodeError) as error:
                problems.append(str(error))
            check(f"wphx build --json with {variables}: every event passes the event contract", problems)
            diagnostics = [
                json.loads(line)["payload"]["diagnostic"]
                for line in done.stdout.splitlines()
                if line.startswith("{") and json.loads(line).get("event") == "diagnostic"
            ]
            return done.returncode, diagnostics

        # A code change, so that the build runs the gate instead of reusing the stored result.
        kitchen = project / quality.SOURCE / "Kitchen.hx"
        kitchen.write_text(kitchen.read_text().replace('return "[" + title;', 'return "(" + title;'))
        (seeds / "seed-slow").write_text("120\n")
        mark = len(log.read_text().splitlines())
        plugin_before = plugin_bytes()
        status, diagnostics = build({VARIABLE: BUILD_LIMIT})
        problems = []
        if status != 6 or [item.get("code") for item in diagnostics] != ["WPHX3402"] or not names_limit(diagnostics[0], BUILD_LIMIT):
            problems.append(f"expected exit 6 with one WPHX3402 that names the limit and {VARIABLE}, got {status} {diagnostics}")
        if plugin_bytes() != plugin_before:
            problems.append("the plugin changed although the gate gave no verdict")
        check("wphx build: a gate past its time limit fails the build with WPHX3402 and publishes nothing", problems)
        # The time limit stops run.php; the formatter it started goes on waiting. Stop it, so that it does not outlive the test.
        for line in quality.calls(log, "phpcbf waiting", mark):
            try:
                os.kill(int(line.split()[2]), signal.SIGKILL)
            except ProcessLookupError:
                pass
        (seeds / "seed-slow").unlink()

        status, diagnostics = build({VARIABLE: "soon"})
        problems = []
        message = str(diagnostics[0].get("message")) if diagnostics else ""
        if status != 2 or [item.get("code") for item in diagnostics] != ["WPHX3403"] or VARIABLE not in message or '"soon"' not in message:
            problems.append(f"expected exit 2 with one WPHX3403 that names {VARIABLE} and its value, got {status} {diagnostics}")
        if plugin_bytes() != plugin_before:
            problems.append("the plugin changed")
        check(f"wphx build: an invalid {VARIABLE} fails with WPHX3403 and publishes nothing", problems)
    # CI runs the shutdown check through this script, in the same lane; it runs whatever the checks above found.
    shutdown = subprocess.run([sys.executable, str(SCRIPT_DIRECTORY / "test-dev-shutdown.py"), *sys.argv[1:2]], check=False)
    if failures:
        raise SystemExit("PHP quality timeout checks failed:\n" + "\n".join(failures))
    print("PHP quality timeout checks passed")
    if shutdown.returncode != 0:
        raise SystemExit("shutdown checks failed (test-dev-shutdown.py, above)")


if __name__ == "__main__":
    main()
