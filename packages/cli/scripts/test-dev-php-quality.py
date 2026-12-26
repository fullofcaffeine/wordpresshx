#!/usr/bin/env python3
"""Check when the PHP quality gate blocks: `wphx dev` lints before publishing and runs the full gate after it.

Run it after `npm --prefix packages/cli run build`:

    python3 packages/cli/scripts/test-dev-php-quality.py [<wphx executable>]

The default executable is packages/cli/build/wphx.js, run with node.
CI runs this script in the dev-php lane of the haxe job and in the
node-range job; test-dev-php-quality-timeout.py checks the gate's time limit,
and test-dev-php-probe.py how often `wphx dev` asks `php` about itself for
the key of the stored result.

`wphx build` and `wphx check` run the pinned PHP quality gate (formatter,
WPCS, PHP compatibility, PHPStan, symbols, autoload) before they publish; it
takes 15-45 s on a busy machine. In `wphx dev`, a build that cannot reuse a
passing result for the same PHP runs only `php -l` on each PHP file that
differs from the live plugin (every PHP file when none is live), publishes,
and then runs the full gate in the background:

- a syntax error found by `php -l`, or a `php` that does not start, fails the
  build with WPHX3400, and nothing is published;
- a passing gate stores the reuse receipt (`.wphx/runtime/php-quality-reuse.json`)
  and says so (WPHX3401, severity info);
- a failing gate reports WPHX3400 as a warning while the plugin stays live,
  and the warning, with the findings, comes again after each later build until
  a gate passes for newer PHP; no receipt is stored;
- a newer publish, or Ctrl-C, stops a running gate and its PHP processes; the
  stopped run stores no receipt, reports nothing and leaves no temporary file;
- the published manifest names no PHP quality validator and the plugin has
  no `.wphx/php-quality.json` until `wphx build` writes them.

The test puts on PATH a `php` that records each call and runs the real PHP.
It can seed failures into what it checks: for a `php -l` call on a file
containing `SEEDED_SYNTAX_ERROR` it lints that file with ` ) ) (` added to the
marker's line, so the real `php -l` reports a real syntax error; while the
file `seed-phpstan` exists, it changes the copy of the plugin that a gate run
checks (a `@return int` on a method that returns a string), so the real
PHPStan reports a real finding; and while `seed-slow` exists, the formatter
that run.php starts waits for the number of seconds the file holds (an ini
file through PHP_INI_SCAN_DIR prepends a script to each PHP process of that
run), so a stop lands after run.php has made its temporary files. While
`seed-low-memory` exists, it runs a copy of run.php that allows PHPStan 128M,
so the real PHPStan runs out of memory. wphx runs
with a TMPDIR of its own, so leftovers can be found. It makes a plugin with a
hook callback with `wphx new plugin` and runs `wphx dev --services=none
--json`; the expected outcomes below are written by hand:

1. the first build lints every PHP file of the plugin, publishes without a
   PHP quality report or validator, and the gate then passes and stores the
   receipt;
2. a code change lints only the callback's PHP file, publishes, passes, and
   stores a new receipt;
3. with seed-phpstan, a code change publishes; the gate fails with a PHPStan
   warning and stores nothing;
4. a comment save publishes nothing (unchanged) and repeats the warning with
   PHPStan's finding;
5. without the seed, a code change publishes and passes; a comment save then
   repeats no warning;
6. a seeded syntax error fails the build with WPHX3400 from `php -l`; nothing
   is published and no gate runs; 7. its fix publishes nothing (unchanged),
   and lints nothing, since a passing result for that PHP is stored;
8. with seed-slow and seed-phpstan, a code change starts a gate that waits in
   the formatter; another code change stops it: its process is gone, it never
   ends on its own, no warning comes, its temporary directory is gone, and
   the next gate passes;
9. a slow gate is running when Ctrl-C stops `wphx dev`: it exits 130, the
   gate's process is gone, and no temporary file of a gate is left;
10. five times: with no stored result, `wphx dev` starts and its first gate
    runs; a comment saved right after `watch-ready` is built;
11. with no `php` on PATH, a code change fails the first build with WPHX3400
    that names `php` as missing, not as a syntax error;
12. with seed-phpstan, `wphx check` of a code change exits 5 with WPHX3400;
    `wphx build` does too and leaves the plugin as it was; without the seed it
    publishes, with the PHP quality report and validator;
13. with seed-low-memory, `wphx build` of a code change exits 6 with WPHX3402,
    which says first that PHPStan ran out of memory and how to report it, and
    leaves the plugin as it was; `wphx dev` publishes the same code and
    prints the message as a warning.
"""

from __future__ import annotations

import json
import os
import re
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
SLUG = "quality-check"
SOURCE = Path("src/quality/check")
OUTPUT = Path("build/wordpress")
PLUGIN = OUTPUT / SLUG
MANIFEST = OUTPUT / "_GeneratedFiles.json"
REPORT = OUTPUT / ".wphx/php-quality.json"
RECEIPT = Path(".wphx/runtime/php-quality-reuse.json")
QUALITY_VALIDATOR = "wphx.plugin-php-quality"
# The temporary directories of a gate run: wphx's stage, and run.php's own.
GATE_TEMPORARY = ("wordpresshx-plugin-quality-", "wordpresshx-php-quality-")

SITE = """package quality.check;

import wordpresshx.WordPress;

final class Site {
\tpublic static final definition = WordPress.plugin({hooks: [Hook.filter(Hooks.theTitle, Kitchen.label)]});
}
"""

KITCHEN = """package quality.check;

// note 0
final class Kitchen {
\tpublic static function label(title:String):String {
\t\treturn "[" + title;
\t}
}
"""

SLOW_PHP = """<?php
if (basename((string) ($_SERVER['SCRIPT_FILENAME'] ?? '')) === 'phpcbf') {
\t$seconds = (int) trim((string) @file_get_contents(getenv('WPHX_TEST_SEEDS') . '/seed-slow'));
\tfile_put_contents((string) getenv('WPHX_TEST_LOG'), 'phpcbf waiting ' . getmypid() . "\\n", FILE_APPEND);
\tsleep($seconds);
}
"""


def php_wrapper(directory: Path, log: Path, seeds: Path) -> Path:
    """`php` on PATH: records each call in `log`, runs the real PHP, and applies the seeds in `seeds` (see the module comment)."""
    real = shutil.which("php")
    if real is None:
        raise SystemExit("the dev PHP quality check requires php on PATH")
    directory.mkdir()
    (seeds / "slow-ini").mkdir()
    (seeds / "slow.php").write_text(SLOW_PHP)
    (seeds / "slow-ini" / "zz-wphx-test-slow.ini").write_text(f"auto_prepend_file={seeds / 'slow.php'}\n")
    q = shlex.quote
    script = directory / "php"
    script.write_text(
        "#!/bin/sh\n"
        f"real={q(real)}\nlog={q(str(log))}\nseeds={q(str(seeds))}\n"
        'if [ "$1" = -l ]; then\n'
        '  printf \'lint %s\\n\' "$2" >>"$log"\n'
        '  if grep -q SEEDED_SYNTAX_ERROR "$2"; then\n'
        "    sed '/SEEDED_SYNTAX_ERROR/s/$/ ) ) (/' \"$2\" | \"$real\" -l\n"
        "    exit $?\n"
        "  fi\n"
        '  exec "$real" "$@"\n'
        "fi\n"
        'case "$1" in\n'
        "  */run.php)\n"
        '    printf \'gate start %s %s\\n\' "$$" "$2" >>"$log"\n'
        '    if [ -f "$seeds/seed-phpstan" ]; then\n'
        "      sed -i.seeded 's/@return mixed The typed callback result/@return int The typed callback result/' \"$2/includes/PrivateBridge.php\"\n"
        '      rm -f "$2/includes/PrivateBridge.php.seeded"\n'
        "    fi\n"
        '    if [ -f "$seeds/seed-low-memory" ]; then\n'
        '      rm -rf "$seeds/low-memory" && mkdir "$seeds/low-memory"\n'
        '      tools=$(dirname "$1")\n'
        '      for file in "$tools"/*; do [ -f "$file" ] && cp "$file" "$seeds/low-memory/"; done\n'
        '      ln -s "$tools/vendor" "$seeds/low-memory/vendor"\n'
        "      sed \"s/PHPSTAN_MEMORY_LIMIT = '768M'/PHPSTAN_MEMORY_LIMIT = '128M'/\" \"$1\" >\"$seeds/low-memory/run.php\"\n"
        "      shift\n"
        '      "$real" "$seeds/low-memory/run.php" "$@"\n'
        '    elif [ -f "$seeds/seed-slow" ]; then\n'
        '      PHP_INI_SCAN_DIR=":$seeds/slow-ini" WPHX_TEST_SEEDS="$seeds" WPHX_TEST_LOG="$log" "$real" "$@"\n'
        "    else\n"
        '      "$real" "$@"\n'
        "    fi\n"
        "    status=$?\n"
        '    printf \'gate end %s %s\\n\' "$$" "$status" >>"$log"\n'
        "    exit $status\n"
        "    ;;\n"
        "esac\n"
        'exec "$real" "$@"\n'
    )
    script.chmod(0o755)
    return directory


def make_project(executable: list[str], scratch: Path, environment: dict[str, str]) -> Path:
    (scratch / "dev").mkdir()
    created = subprocess.run(
        executable + ["new", "plugin", SLUG, "--project", str(scratch / "dev")], env=environment, text=True, capture_output=True, check=False
    )
    if created.returncode != 0:
        raise SystemExit("wphx new plugin failed:\n" + created.stdout + created.stderr)
    project = scratch / "dev" / SLUG
    warm.write(project / SOURCE / "Site.hx", SITE)
    warm.write(project / SOURCE / "Kitchen.hx", KITCHEN)
    return project


def calls(log: Path, kind: str, start: int = 0) -> list[str]:
    return [line for line in log.read_text().splitlines()[start:] if line.startswith(kind)]


def wait_until(condition, seconds: float) -> bool:
    deadline = time.monotonic() + seconds
    while not condition():
        if time.monotonic() > deadline:
            return False
        time.sleep(0.25)
    return True


def alive(pid: int) -> bool:
    try:
        os.kill(pid, 0)
    except ProcessLookupError:
        return False
    except PermissionError:
        return True
    return True


def leftovers(temporary: Path) -> list[str]:
    return sorted(entry.name for entry in temporary.iterdir() if entry.name.startswith(GATE_TEMPORARY))


def diagnostics(session, code: str, after: int, severity: str | None = None) -> list[dict[str, object]]:
    return [
        value["payload"]["diagnostic"]
        for value in session.events[after:]
        if value.get("event") == "diagnostic"
        and value["payload"].get("diagnostic", {}).get("code") == code
        and (severity is None or value["payload"]["diagnostic"].get("severity") == severity)
    ]


def gate_verdict(session, after: int, codes: tuple[str, ...] = ("WPHX3401", "WPHX3400"), timeout: float = 240) -> dict[str, object]:
    """The background gate's next verdict after event `after`, or {} when none comes within `timeout` seconds."""
    try:
        index = session.wait_for(
            lambda value: value.get("event") == "diagnostic"
            and value["payload"].get("diagnostic", {}).get("code") in codes
            and value["payload"]["diagnostic"].get("severity") in ("info", "warning"),
            after,
            timeout=timeout,
        )
    except SystemExit:
        return {}
    return session.events[index]["payload"]["diagnostic"]


def payload(value: dict[str, object]) -> dict[str, object]:
    found = value.get("payload")
    return found if isinstance(found, dict) else {}


def main() -> None:
    # wphx runs in the test's projects, so a path relative to the current directory is made absolute.
    argument = sys.argv[1] if len(sys.argv) > 1 else None
    executable = ["node", str(PACKAGE / "build/wphx.js")] if argument is None else [str(Path(argument).resolve()) if os.sep in argument else argument]
    temporary_parent = Path(os.environ.get("TMPDIR", "/tmp")).resolve()
    failures: list[str] = []

    def check(name: str, problems: list[str]) -> None:
        if problems:
            failures.append(name + ": " + "; ".join(problems))
            print(f"✗ {name}\n  " + "\n  ".join(problems), flush=True)
        else:
            print(f"✓ {name}", flush=True)

    with tempfile.TemporaryDirectory(prefix="wordpresshx-dev-quality-", dir=temporary_parent) as directory:
        scratch = Path(directory).resolve()
        log = scratch / "php-calls.log"
        log.touch()
        seeds = scratch / "seeds"
        seeds.mkdir()
        temporary = scratch / "tmp"
        temporary.mkdir()
        original_path = os.environ.get("PATH", "")
        environment = {**os.environ, "TMPDIR": str(temporary), "PATH": str(php_wrapper(scratch / "tools", log, seeds)) + os.pathsep + original_path}
        project = make_project(executable, scratch, environment)
        kitchen = project / SOURCE / "Kitchen.hx"
        log.write_text("")

        def validators() -> list[str]:
            return [str(item["validatorId"]) for item in json.loads((project / MANIFEST).read_text())["validators"]]

        def plugin_bytes() -> dict[Path, bytes]:
            return {path: path.read_bytes() for path in (project / PLUGIN).rglob("*") if path.is_file()}

        def toggle(old: str, new: str):
            return lambda: warm.replace(kitchen, old, new)

        def next_note() -> None:
            text = kitchen.read_text()
            found = re.search(r"// note (\d+)", text)
            assert found is not None
            number = int(found.group(1))
            warm.write(kitchen, text.replace(f"// note {number}", f"// note {number + 1}"))

        def slow_gate(after: int) -> tuple[int, Path]:
            """Wait until a gate that started after line `after` of the log waits in the formatter; its pid and stage."""
            if not wait_until(lambda: len(calls(log, "phpcbf waiting", after)) > 0, 180):
                raise SystemExit("the slow gate did not reach the formatter")
            started = calls(log, "gate start", after)[-1].split()
            return int(started[2]), Path(started[3]).parent

        session = warm.Session(executable, project, environment)

        def save(edit) -> tuple[int, int]:
            """Run `edit`; return the index of the first event after it and of the build's outcome."""
            before = len(session.events)
            edit()
            return before, session.settle(before)

        def quality_reason(start: int, end: int) -> str:
            reasons = [
                str(payload(value).get("reason", ""))
                for value in session.events[start:end + 1]
                if value.get("event") == "stage-completed" and value.get("stage") == "format-and-static-check"
            ]
            return reasons[-1] if reasons else ""

        try:
            ready = session.wait_for(lambda value: value.get("event") == "watch-ready", 0)
            published = [index for index in range(ready) if session.events[index].get("event") == "build-published"]
            problems = [] if published else ["the first build did not publish"]
            php_files = sorted(path for path in (project / PLUGIN).rglob("*.php"))
            if len(calls(log, "lint")) != len(php_files):
                problems.append(f"expected one php -l per PHP file ({len(php_files)}), got {len(calls(log, 'lint'))}")
            if not quality_reason(0, ready).startswith(f"php -l passed for {len(php_files)} changed PHP files"):
                problems.append(f"unexpected quality stage reason: {quality_reason(0, ready)!r}")
            if (project / REPORT).exists() or QUALITY_VALIDATOR in validators():
                problems.append("the published generation carries a PHP quality report or validator")
            verdict = gate_verdict(session, published[0] if published else 0)
            if verdict.get("code") != "WPHX3401":
                problems.append(f"no passing verdict of a background gate: {verdict}")
            if not (project / RECEIPT).is_file():
                problems.append("no reuse receipt was stored")
            check("the first build lints every PHP file, publishes, then the gate passes and stores the receipt", problems)

            receipt = (project / RECEIPT).read_bytes()
            lints = len(calls(log, "lint"))
            start, outcome = save(toggle('return "[" + title;', 'return "(" + title;'))
            problems = [] if session.events[outcome].get("event") == "build-published" else ["the code change did not publish"]
            changed = calls(log, "lint")[lints:]
            if [Path(line.split(" ", 1)[1]).name for line in changed] != ["Kitchen.php"]:
                problems.append(f"expected php -l of Kitchen.php only, got {changed}")
            if gate_verdict(session, outcome).get("code") != "WPHX3401":
                problems.append("the gate did not pass")
            if (project / RECEIPT).read_bytes() == receipt:
                problems.append("the receipt was not replaced")
            check("a code change lints only the changed PHP file, publishes, and the gate passes", problems)

            receipt = (project / RECEIPT).read_bytes()
            (seeds / "seed-phpstan").touch()
            start, outcome = save(toggle('return "(" + title;', 'return "<" + title;'))
            problems = []
            if session.events[outcome].get("event") != "build-published" or payload(session.events[outcome]).get("reason") == "unchanged":
                problems.append("the code change did not publish")
            failure = gate_verdict(session, outcome)
            if failure.get("code") != "WPHX3400" or failure.get("severity") != "warning" or "PHPStan" not in str(failure.get("message")):
                problems.append(f"expected a PHPStan warning (WPHX3400), got {failure}")
            if (project / RECEIPT).read_bytes() != receipt:
                problems.append("a failing gate changed the receipt")
            if '"<"' not in "".join(path.read_text() for path in (project / PLUGIN).rglob("Kitchen.php")):
                problems.append("the published plugin is not the new code")
            check("a seeded PHPStan finding: the plugin is published, the gate warns and stores nothing", problems)

            gates = len(calls(log, "gate start"))
            start, outcome = save(next_note)
            problems = [] if payload(session.events[outcome]).get("reason") == "unchanged" else ["the comment save published"]
            time.sleep(2)
            repeated = [str(found.get("message")) for found in diagnostics(session, "WPHX3400", start, "warning") if "still fails" in str(found.get("message"))]
            if not repeated:
                problems.append("the warning was not repeated after the build")
            elif "PrivateBridge.php:" not in repeated[0] or "should return int" not in repeated[0]:
                problems.append(f"the repeated warning lost PHPStan's finding: {repeated[0][:600]}")
            if len(calls(log, "gate start")) != gates:
                problems.append("an unchanged build started a gate")
            check("a comment save publishes nothing and repeats the warning with the finding", problems)

            (seeds / "seed-phpstan").unlink()
            start, outcome = save(toggle('return "<" + title;', 'return "{" + title;'))
            problems = [] if gate_verdict(session, outcome).get("code") == "WPHX3401" else ["the gate did not pass"]
            check("without the seed, a code change publishes and the gate passes", problems)
            start, outcome = save(next_note)
            time.sleep(2)
            problems = [] if not diagnostics(session, "WPHX3400", start) else ["a warning came after the gate passed"]
            check("after the gate passes, a save repeats no warning", problems)

            plugin_before = plugin_bytes()
            gates = len(calls(log, "gate start"))
            start, outcome = save(toggle('return "{" + title;', 'return "SEEDED_SYNTAX_ERROR" + title;'))
            problems = [] if session.events[outcome].get("event") == "build-retained" else ["the build with a syntax error was not retained"]
            errors = diagnostics(session, "WPHX3400", start, "error")
            if len(errors) != 1 or "php -l" not in str(errors[0].get("message")) or "Kitchen.php" not in str(errors[0].get("message")):
                problems.append(f"expected one WPHX3400 error from php -l naming Kitchen.php, got {errors}")
            if plugin_bytes() != plugin_before:
                problems.append("the plugin folder changed")
            time.sleep(2)
            if len(calls(log, "gate start")) != gates:
                problems.append("a gate ran for a build that failed")
            check("a seeded syntax error fails the build before publishing", problems)

            lints = len(calls(log, "lint"))
            start, outcome = save(toggle('return "SEEDED_SYNTAX_ERROR" + title;', 'return "{" + title;'))
            problems = [] if payload(session.events[outcome]).get("reason") == "unchanged" else ["the fix published"]
            if len(calls(log, "lint")) != lints:
                problems.append("the fix linted PHP that has a stored passing result")
            check("its fix publishes nothing and lints nothing", problems)

            (seeds / "seed-slow").write_text("30\n")
            (seeds / "seed-phpstan").touch()
            mark = len(log.read_text().splitlines())
            slow_start, outcome = save(toggle('return "{" + title;', 'return "#" + title;'))
            pid, stage_root = slow_gate(mark)
            (seeds / "seed-slow").unlink()
            (seeds / "seed-phpstan").unlink()
            start, outcome = save(toggle('return "#" + title;', 'return "%" + title;'))
            problems = []
            if not wait_until(lambda: not alive(pid), 15):
                problems.append("the stopped gate's process is still running")
            if not wait_until(lambda: not stage_root.exists(), 15):
                problems.append(f"the stopped gate left its temporary directory: {sorted(p.name for p in stage_root.rglob('*'))[:10]}")
            # run.php's own directory belongs inside the run's directory; one directly in TMPDIR outlives the run.
            if [name for name in leftovers(temporary) if name.startswith("wordpresshx-php-quality-")]:
                problems.append(f"run.php's temporary directory is left in TMPDIR: {leftovers(temporary)}")
            if gate_verdict(session, outcome).get("code") != "WPHX3401":
                problems.append("the newer gate did not pass")
            if [line for line in calls(log, "gate end") if line.split()[2] == str(pid)]:
                problems.append("the stopped run went on to the end")
            if diagnostics(session, "WPHX3400", slow_start):
                problems.append("the stopped run reported a warning")
            check("a newer publish stops a gate inside run.php: no process, no temporary file, no verdict", problems)

            (seeds / "seed-slow").write_text("60\n")
            mark = len(log.read_text().splitlines())
            save(toggle('return "%" + title;', 'return "&" + title;'))
            pid, stage_root = slow_gate(mark)
            status = session.stop()
            problems = [] if status == 130 else [f"wphx dev exited {status}"]
            if not wait_until(lambda: not alive(pid), 15):
                problems.append("the gate's process is still running after Ctrl-C")
            if not wait_until(lambda: not leftovers(temporary), 15):
                problems.append(f"temporary files of a gate are left after Ctrl-C: {leftovers(temporary)}")
            (seeds / "seed-slow").unlink()
            check("Ctrl-C during a gate exits 130 and leaves no gate process or temporary file", problems)
        finally:
            session.stop()

        problems = []
        for trial in range(5):
            (project / RECEIPT).unlink(missing_ok=True)
            next_note()
            session = warm.Session(executable, project, environment)
            try:
                session.wait_for(lambda value: value.get("event") == "watch-ready", 0)
                before = len(session.events)
                next_note()
                try:
                    scheduled = session.wait_for(lambda value: value.get("event") == "rebuild-scheduled", before, timeout=60)
                    session.wait_for(lambda value: value.get("event") in ("build-published", "build-retained"), scheduled)
                except SystemExit:
                    problems.append(f"trial {trial + 1}: the save right after watch-ready was not built within 60 s")
            finally:
                session.stop()
        check("five times, a save right after watch-ready, while the first gate runs, is built", problems)

        sandbox = scratch / "no-php"
        sandbox.mkdir()
        for tool in ("node", "npm", "lix", "haxe", "haxelib"):
            found = shutil.which(tool, path=original_path)
            if found is not None:
                (sandbox / tool).symlink_to(found)
        toggle('return "&" + title;', 'return "~" + title;')()
        session = warm.Session(executable, project, {**environment, "PATH": str(sandbox)})
        try:
            ready = session.wait_for(lambda value: value.get("event") == "watch-ready", 0)
            errors = diagnostics(session, "WPHX3400", 0, "error")
            problems = [] if not any(value.get("event") == "build-published" for value in session.events[:ready]) else ["the build published"]
            message = str(errors[0].get("message")) if errors else ""
            remediations = " ".join(str(item) for item in errors[0].get("remediations", [])) if errors else ""
            if len(errors) != 1 or "`php` did not start" not in message or "found an error" in message or "PATH" not in remediations:
                problems.append(f"expected one WPHX3400 that names a missing php, got {errors}")
            check("without php on PATH, the first build names php as missing and publishes nothing", problems)
        finally:
            session.stop()

        (seeds / "seed-phpstan").touch()
        toggle('return "~" + title;', 'return "=" + title;')()

        def run(command: str) -> tuple[int, list[str]]:
            done = subprocess.run(executable + [command, "--json"], cwd=project, env=environment, text=True, capture_output=True, check=False, timeout=900)
            codes = [
                json.loads(line)["payload"]["diagnostic"]["code"]
                for line in done.stdout.splitlines()
                if line.startswith("{") and json.loads(line).get("event") == "diagnostic"
            ]
            return done.returncode, codes

        status, codes = run("check")
        check("wphx check blocks on the seeded PHPStan finding", [] if status == 5 and codes == ["WPHX3400"] else [f"expected exit 5 with WPHX3400, got {status} {codes}"])
        plugin_before = plugin_bytes()
        status, codes = run("build")
        problems = [] if status == 5 and codes == ["WPHX3400"] else [f"expected exit 5 with WPHX3400, got {status} {codes}"]
        if plugin_bytes() != plugin_before:
            problems.append("wphx build changed the plugin although the gate failed")
        check("wphx build blocks on the seeded PHPStan finding", problems)
        (seeds / "seed-phpstan").unlink()
        status, codes = run("build")
        problems = [] if status == 0 else [f"wphx build exited {status}: {codes}"]
        if not (project / REPORT).is_file() or QUALITY_VALIDATOR not in validators():
            problems.append("the generation wphx build published has no PHP quality report or validator")
        check("without the seed, wphx build publishes with the PHP quality report", problems)

        def names_memory(found: dict[str, object], start: str) -> bool:
            advice = " ".join(str(item) for item in found.get("remediations", []))
            message = str(found.get("message"))
            return message.startswith(start) and message.endswith("does not change it.") and "/includes/" not in message and "wordpresshx/issues" in advice

        stopped = "PHPStan public level 6 needed more than the 128M of memory that wphx allows it"
        (seeds / "seed-low-memory").touch()
        toggle('return "=" + title;', 'return "+" + title;')()
        plugin_before = plugin_bytes()
        done = subprocess.run(executable + ["build", "--json"], cwd=project, env=environment, text=True, capture_output=True, check=False, timeout=900)
        found = [
            json.loads(line)["payload"]["diagnostic"]
            for line in done.stdout.splitlines()
            if line.startswith("{") and json.loads(line).get("event") == "diagnostic"
        ]
        problems = []
        if done.returncode != 6 or [item.get("code") for item in found] != ["WPHX3402"] or not names_memory(found[0], stopped):
            problems.append(f"expected exit 6 with one WPHX3402 that names PHPStan's memory limit first, got {done.returncode} {found}")
        if plugin_bytes() != plugin_before:
            problems.append("wphx build changed the plugin although the gate gave no verdict")
        check("wphx build: PHPStan out of memory is said first, with how to report it, and publishes nothing", problems)

        session = warm.Session(executable, project, environment)
        try:
            ready = session.wait_for(lambda value: value.get("event") == "watch-ready", 0)
            warning = gate_verdict(session, 0, ("WPHX3402", "WPHX3401", "WPHX3400"))
            problems = [] if any(value.get("event") == "build-published" for value in session.events[:ready]) else ["the build did not publish"]
            if warning.get("code") != "WPHX3402" or warning.get("severity") != "warning" or stopped not in str(warning.get("message")):
                problems.append(f"expected a WPHX3402 warning that names PHPStan's memory limit, got {warning}")
            check("wphx dev: PHPStan out of memory is a warning, not a finding", problems)
        finally:
            session.stop()
        (seeds / "seed-low-memory").unlink()
    if failures:
        raise SystemExit("dev PHP quality checks failed:\n" + "\n".join(failures))
    print("dev PHP quality checks passed")


if __name__ == "__main__":
    main()
