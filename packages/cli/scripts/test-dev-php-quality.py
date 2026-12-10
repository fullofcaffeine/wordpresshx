#!/usr/bin/env python3
"""Check when the PHP quality gate blocks: `wphx dev` lints before publishing and runs the full gate after it.

Run it after `npm --prefix packages/cli run build`:

    python3 packages/cli/scripts/test-dev-php-quality.py [<wphx executable>]

The default executable is packages/cli/build/wphx.js, run with node.
`scripts/examples/test-quick-start.sh` runs this script with the wphx it
builds and links.

`wphx build` and `wphx check` run the pinned PHP quality gate (formatter,
WPCS, PHP compatibility, PHPStan, symbols, autoload) before they publish; it
takes 15-45 s on a busy machine. In `wphx dev`, a build that cannot reuse a
passing result for the same PHP runs only `php -l` on each PHP file that
differs from the live plugin (every PHP file when none is live), publishes,
and then runs the full gate in the background:

- a syntax error found by `php -l` fails the build with WPHX3400, and nothing
  is published;
- a passing gate stores the reuse receipt (`.wphx/runtime/php-quality-reuse.json`)
  and says so (WPHX3401, severity info);
- a failing gate reports WPHX3400 as a warning while the plugin stays live,
  and the warning comes again after each later build until a gate passes for
  newer PHP; no receipt is stored;
- a newer publish cancels a running gate: the cancelled run stores no
  receipt and reports nothing;
- the published manifest names no PHP quality validator and the plugin has
  no `.wphx/php-quality.json` until `wphx build` writes them.

The test puts on PATH a `php` that records each call and runs the real PHP.
It can seed two failures into what it checks: for a `php -l` call on a file
containing `SEEDED_SYNTAX_ERROR` it lints that file with ` ) ) (` added to the
marker's line, so the real `php -l` reports a real syntax error; and while the
file `seed-phpstan` exists, it changes the copy of the plugin that a gate run
checks (a `@return int` on a method that returns a string), so the real
PHPStan reports a real finding. While `seed-slow` exists, a gate run waits
30 s first. It makes a plugin with a hook callback with `wphx new plugin` and
runs `wphx dev --services=none --json`; the expected outcomes below are
written by hand:

1. the first build lints every PHP file of the plugin, publishes without a
   PHP quality report or validator, and the gate then passes and stores the
   receipt;
2. a code change lints only the callback's PHP file, publishes, passes, and
   stores a new receipt;
3. with seed-phpstan, a code change publishes; the gate fails with a PHPStan
   warning and stores nothing;
4. a comment save publishes nothing (unchanged) and repeats the warning;
5. without the seed, a code change publishes and passes; a comment save then
   repeats no warning;
6. a seeded syntax error fails the build with WPHX3400 from `php -l`; nothing
   is published and no gate runs; 7. its fix publishes nothing (unchanged),
   and lints nothing, since a passing result for that PHP is stored;
8. with seed-slow and seed-phpstan, a code change starts a slow failing gate;
   without them, another code change cancels it: that run never ends on its
   own, and no warning comes, while the next gate passes;
9. after Ctrl-C, with seed-phpstan, `wphx build` of a code change fails with
   WPHX3400 and leaves the plugin as it was; without the seed it publishes,
   with the PHP quality report and validator.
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
SLUG = "quality-check"
SOURCE = Path("src/quality/check")
OUTPUT = Path("build/wordpress")
PLUGIN = OUTPUT / SLUG
MANIFEST = OUTPUT / "_GeneratedFiles.json"
REPORT = OUTPUT / ".wphx/php-quality.json"
RECEIPT = Path(".wphx/runtime/php-quality-reuse.json")
QUALITY_VALIDATOR = "wphx.plugin-php-quality"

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


def php_wrapper(directory: Path, log: Path, seeds: Path) -> Path:
    real = shutil.which("php")
    if real is None:
        raise SystemExit("the dev PHP quality check requires php on PATH")
    directory.mkdir()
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
        '    printf \'gate start %s\\n\' "$$" >>"$log"\n'
        '    if [ -f "$seeds/seed-slow" ]; then sleep 30; fi\n'
        '    if [ -f "$seeds/seed-phpstan" ]; then\n'
        "      sed -i.seeded 's/@return mixed The typed callback result/@return int The typed callback result/' \"$2/includes/PrivateBridge.php\"\n"
        '      rm -f "$2/includes/PrivateBridge.php.seeded"\n'
        "    fi\n"
        '    "$real" "$@"\n'
        "    status=$?\n"
        '    printf \'gate end %s %s\\n\' "$$" "$status" >>"$log"\n'
        "    exit $status\n"
        "    ;;\n"
        "esac\n"
        'exec "$real" "$@"\n'
    )
    script.chmod(0o755)
    return directory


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

    with tempfile.TemporaryDirectory(prefix="wordpresshx-dev-quality-", dir=temporary_parent) as directory:
        scratch = Path(directory).resolve()
        log = scratch / "php-calls.log"
        log.touch()
        seeds = scratch / "seeds"
        seeds.mkdir()
        environment = {**os.environ, "PATH": str(php_wrapper(scratch / "tools", log, seeds)) + os.pathsep + os.environ.get("PATH", "")}
        (scratch / "dev").mkdir()
        created = subprocess.run(
            executable + ["new", "plugin", SLUG, "--project", str(scratch / "dev")], env=environment, text=True, capture_output=True, check=False
        )
        if created.returncode != 0:
            raise SystemExit("wphx new plugin failed:\n" + created.stdout + created.stderr)
        project = scratch / "dev" / SLUG
        warm.write(project / SOURCE / "Site.hx", SITE)
        warm.write(project / SOURCE / "Kitchen.hx", KITCHEN)
        kitchen = project / SOURCE / "Kitchen.hx"
        log.write_text("")
        session = warm.Session(executable, project, environment)

        def calls(kind: str, start: int = 0) -> list[str]:
            return [line for line in log.read_text().splitlines()[start:] if line.startswith(kind)]

        def diagnostics(code: str, after: int, severity: str | None = None) -> list[dict[str, object]]:
            return [
                value["payload"]["diagnostic"]
                for value in session.events[after:]
                if value.get("event") == "diagnostic"
                and value["payload"].get("diagnostic", {}).get("code") == code
                and (severity is None or value["payload"]["diagnostic"].get("severity") == severity)
            ]

        def gate_verdict(after: int) -> dict[str, object]:
            """The background gate's verdict after event `after`; empty when none comes within 240 s (a gate stops after 120 s)."""
            try:
                index = session.wait_for(
                    lambda value: value.get("event") == "diagnostic"
                    and value["payload"].get("diagnostic", {}).get("code") in ("WPHX3401", "WPHX3400")
                    and value["payload"]["diagnostic"].get("severity") in ("info", "warning"),
                    after,
                    timeout=240,
                )
            except SystemExit:
                return {}
            return session.events[index]["payload"]["diagnostic"]

        def payload(value: dict[str, object]) -> dict[str, object]:
            found = value.get("payload")
            return found if isinstance(found, dict) else {}

        def quality_reason(start: int, end: int) -> str:
            reasons = [
                str(payload(value).get("reason", ""))
                for value in session.events[start:end + 1]
                if value.get("event") == "stage-completed" and value.get("stage") == "format-and-static-check"
            ]
            return reasons[-1] if reasons else ""

        def validators() -> list[str]:
            return [str(item["validatorId"]) for item in json.loads((project / MANIFEST).read_text())["validators"]]

        def save(edit) -> tuple[int, int]:
            """Run `edit`; return the index of the first event after it and of the build's outcome."""
            before = len(session.events)
            edit()
            return before, session.settle(before)

        def toggle(old: str, new: str):
            return lambda: warm.replace(kitchen, old, new)

        try:
            ready = session.wait_for(lambda value: value.get("event") == "watch-ready", 0)
            published = [index for index in range(ready) if session.events[index].get("event") == "build-published"]
            problems = [] if published else ["the first build did not publish"]
            php_files = sorted(path for path in (project / PLUGIN).rglob("*.php"))
            if len(calls("lint")) != len(php_files):
                problems.append(f"expected one php -l per PHP file ({len(php_files)}), got {len(calls('lint'))}")
            if not quality_reason(0, ready).startswith(f"php -l passed for {len(php_files)} changed PHP files"):
                problems.append(f"unexpected quality stage reason: {quality_reason(0, ready)!r}")
            if (project / REPORT).exists() or QUALITY_VALIDATOR in validators():
                problems.append("the published generation carries a PHP quality report or validator")
            verdict = gate_verdict(published[0] if published else 0)
            if verdict.get("code") != "WPHX3401":
                problems.append(f"no passing verdict of a background gate: {verdict}")
            if not (project / RECEIPT).is_file():
                problems.append("no reuse receipt was stored")
            check("the first build lints every PHP file, publishes, then the gate passes and stores the receipt", problems)

            receipt = (project / RECEIPT).read_bytes()
            lints = len(calls("lint"))
            start, outcome = save(toggle('return "[" + title;', 'return "(" + title;'))
            problems = [] if session.events[outcome].get("event") == "build-published" else ["the code change did not publish"]
            changed = calls("lint", 0)[lints:]
            if [Path(line.split(" ", 1)[1]).name for line in changed] != ["Kitchen.php"]:
                problems.append(f"expected php -l of Kitchen.php only, got {changed}")
            if gate_verdict(outcome).get("code") != "WPHX3401":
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
            failure = gate_verdict(outcome)
            if failure.get("code") != "WPHX3400" or failure.get("severity") != "warning" or "PHPStan" not in str(failure.get("message")):
                problems.append(f"expected a PHPStan warning (WPHX3400), got {failure}")
            if (project / RECEIPT).read_bytes() != receipt:
                problems.append("a failing gate changed the receipt")
            if '"<"' not in "".join(path.read_text() for path in (project / PLUGIN).rglob("Kitchen.php")):
                problems.append("the published plugin is not the new code")
            check("a seeded PHPStan finding: the plugin is published, the gate warns and stores nothing", problems)

            gates = len(calls("gate start"))
            start, outcome = save(toggle("// note 0", "// note 1"))
            problems = [] if payload(session.events[outcome]).get("reason") == "unchanged" else ["the comment save published"]
            time.sleep(2)
            if not [found for found in diagnostics("WPHX3400", start, "warning") if "still fails" in str(found.get("message"))]:
                problems.append("the warning was not repeated after the build")
            if len(calls("gate start")) != gates:
                problems.append("an unchanged build started a gate")
            check("a comment save publishes nothing and repeats the warning", problems)

            (seeds / "seed-phpstan").unlink()
            start, outcome = save(toggle('return "<" + title;', 'return "{" + title;'))
            problems = [] if gate_verdict(outcome).get("code") == "WPHX3401" else ["the gate did not pass"]
            check("without the seed, a code change publishes and the gate passes", problems)
            start, outcome = save(toggle("// note 1", "// note 2"))
            time.sleep(2)
            problems = [] if not diagnostics("WPHX3400", start) else ["a warning came after the gate passed"]
            check("after the gate passes, a save repeats no warning", problems)

            plugin_before = {path: path.read_bytes() for path in (project / PLUGIN).rglob("*") if path.is_file()}
            gates = len(calls("gate start"))
            start, outcome = save(toggle('return "{" + title;', 'return "SEEDED_SYNTAX_ERROR" + title;'))
            problems = [] if session.events[outcome].get("event") == "build-retained" else ["the build with a syntax error was not retained"]
            errors = diagnostics("WPHX3400", start, "error")
            if len(errors) != 1 or "php -l" not in str(errors[0].get("message")) or "Kitchen.php" not in str(errors[0].get("message")):
                problems.append(f"expected one WPHX3400 error from php -l naming Kitchen.php, got {errors}")
            if {path: path.read_bytes() for path in (project / PLUGIN).rglob("*") if path.is_file()} != plugin_before:
                problems.append("the plugin folder changed")
            time.sleep(2)
            if len(calls("gate start")) != gates:
                problems.append("a gate ran for a build that failed")
            check("a seeded syntax error fails the build before publishing", problems)

            lints = len(calls("lint"))
            start, outcome = save(toggle('return "SEEDED_SYNTAX_ERROR" + title;', 'return "{" + title;'))
            problems = [] if payload(session.events[outcome]).get("reason") == "unchanged" else ["the fix published"]
            if len(calls("lint")) != lints:
                problems.append("the fix linted PHP that has a stored passing result")
            check("its fix publishes nothing and lints nothing", problems)

            (seeds / "seed-slow").touch()
            (seeds / "seed-phpstan").touch()
            gates = len(calls("gate start"))
            slow_start, outcome = save(toggle('return "{" + title;', 'return "#" + title;'))
            deadline = time.monotonic() + 120
            while len(calls("gate start")) == gates:
                if time.monotonic() > deadline:
                    raise SystemExit("the slow gate did not start")
                time.sleep(0.5)
            slow = calls("gate start")[gates].split()[-1]
            (seeds / "seed-slow").unlink()
            (seeds / "seed-phpstan").unlink()
            start, outcome = save(toggle('return "#" + title;', 'return "%" + title;'))
            problems = []
            if gate_verdict(outcome).get("code") != "WPHX3401":
                problems.append("the newer gate did not pass")
            if diagnostics("WPHX3400", slow_start):
                problems.append("the cancelled run reported a warning")
            # Not cancelled, the slow run would end about 30 s plus one gate after it started.
            time.sleep(50)
            if [line for line in calls("gate end") if line.split()[2] == slow]:
                problems.append("the cancelled run went on to the end")
            if diagnostics("WPHX3400", slow_start):
                problems.append("the cancelled run reported a warning later")
            check("a newer publish cancels a running gate, which then stores and reports nothing", problems)
        finally:
            status = session.stop()
            check("Ctrl-C stops wphx dev", [] if status == 130 else [f"wphx dev exited {status}"])

        plugin_before = {path: path.read_bytes() for path in (project / PLUGIN).rglob("*") if path.is_file()}
        (seeds / "seed-phpstan").touch()
        warm.replace(kitchen, 'return "%" + title;', 'return "&" + title;')
        built = subprocess.run(executable + ["build", "--json"], cwd=project, env=environment, text=True, capture_output=True, check=False, timeout=900)
        codes = [
            json.loads(line)["payload"]["diagnostic"]["code"]
            for line in built.stdout.splitlines()
            if line.startswith("{") and json.loads(line).get("event") == "diagnostic"
        ]
        problems = [] if built.returncode == 6 and codes == ["WPHX3400"] else [f"expected exit 6 with WPHX3400, got {built.returncode} {codes}"]
        if {path: path.read_bytes() for path in (project / PLUGIN).rglob("*") if path.is_file()} != plugin_before:
            problems.append("wphx build changed the plugin although the gate failed")
        check("wphx build blocks on the seeded PHPStan finding", problems)
        (seeds / "seed-phpstan").unlink()
        built = subprocess.run(executable + ["build", "--json"], cwd=project, env=environment, text=True, capture_output=True, check=False, timeout=900)
        problems = [] if built.returncode == 0 else [f"wphx build exited {built.returncode}: {built.stderr.strip()[:1500]}"]
        if not (project / REPORT).is_file() or QUALITY_VALIDATOR not in validators():
            problems.append("the generation wphx build published has no PHP quality report or validator")
        check("without the seed, wphx build publishes with the PHP quality report", problems)
    if failures:
        raise SystemExit("dev PHP quality checks failed:\n" + "\n".join(failures))
    print("dev PHP quality checks passed")


if __name__ == "__main__":
    main()
