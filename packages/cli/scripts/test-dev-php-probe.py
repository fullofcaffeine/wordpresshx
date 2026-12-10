#!/usr/bin/env python3
"""Check that `wphx dev` asks `php` about itself once, and again only when what the answer depends on changes.

Run it after `npm --prefix packages/cli run build`:

    python3 packages/cli/scripts/test-dev-php-probe.py [<wphx executable>]

The default executable is packages/cli/build/wphx.js, run with node.
test-dev-php-quality.py runs this script's checks after its own, so CI runs
them in the dev-warm lane of the haxe job and in the node-range job.

The key of the PHP quality reuse record includes what the `php` on PATH
reports about itself: its binary, version, ini files, extensions and ini
directories. Asking starts a PHP process (55-80 ms on a busy machine), and
`wphx dev` needs the key for every build, so a wphx process keeps the answer
and asks again only when PATH, PHPRC, PHP_INI_SCAN_DIR, the binary, an ini
file or an ini directory changes. When the `php` on PATH is not the binary
PHP reports (a wrapper or a version manager's shim), it asks every time.

The test puts on PATH a `php` that records each question (a `php -r` call
with the probe's code) and runs the real PHP under its own name (`exec -a`),
so that PHP reports this file as its binary. It adds a directory of its own
to PHP's ini scan directories (PHP_INI_SCAN_DIR with an empty first entry,
which keeps PHP's own: on Linux, extensions such as tokenizer are loaded
from there). It makes a plugin with `wphx new plugin`, builds it
once with `wphx build` (which stores a passing PHP quality result), runs
`wphx dev --services=none --json`, and counts the questions after each step.
Each save adds or removes a space in the hook callback's code, so wphx dev
builds again, and the plugin stays the same bytes.

1. the first build asks once and reuses the stored result;
2. two saves ask no more;
3. the `php` file's modification time changes: one more question;
4. an ini file is added to the scan directory: one more question, and the
   build does not reuse the stored result (the scanned files are part of
   the key);
5. a save: no more questions;
6. the ini file is rewritten with other bytes: one more question.

Then, in a second session, the `php` on PATH is a script that runs the real
PHP under the real binary's name, so PHP reports another binary: the first
build and each of two saves ask once.

The expected counts are written here by hand.
"""

from __future__ import annotations

import os
import shlex
import shutil
import subprocess
import sys
import tempfile
from importlib import import_module
from pathlib import Path

SCRIPT_DIRECTORY = Path(__file__).resolve().parent
sys.path.insert(0, str(SCRIPT_DIRECTORY))
warm = import_module("test-warm-server")

PACKAGE = SCRIPT_DIRECTORY.parent
SLUG = "probe-check"
SOURCE = Path("src/probe/check")
SITE = """package probe.check;

import wordpresshx.WordPress;

final class Site {
\tpublic static final definition = WordPress.plugin({hooks: [Hook.filter(Hooks.theTitle, Kitchen.label)]});
}
"""
KITCHEN = """package probe.check;

final class Kitchen {
\tpublic static function label(title:String):String {
\t\treturn "[" + title + "]";
\t}
}
"""
# A word of the probe's PHP code, which no other `php` call of wphx or of the PHP quality gate contains.
PROBE_MARK = "php_ini_scanned_files"
REUSED = "reused the last passing PHP quality result"


def php_tools(directory: Path, log: Path, own_name: bool) -> Path:
    """A `php` that records each probe call in `log` and runs the real PHP: as this file (`own_name`) or as the real binary."""
    real = shutil.which("php")
    if real is None:
        raise SystemExit("the dev PHP probe check requires php on PATH")
    binary = Path(real).resolve()
    directory.mkdir()
    script = directory / "php"
    name = script if own_name else binary
    script.write_text(
        "#!/bin/bash\n"
        f'case "$*" in *{PROBE_MARK}*) printf \'probe\\n\' >>{shlex.quote(str(log))} ;; esac\n'
        f'exec -a {shlex.quote(str(name))} {shlex.quote(str(binary))} "$@"\n'
    )
    script.chmod(0o755)
    return directory


def questions(log: Path) -> int:
    return log.read_text(encoding="utf-8").splitlines().count("probe")


def main() -> None:
    # wphx runs in the test's project, so a path relative to the current directory is made absolute.
    argument = sys.argv[1] if len(sys.argv) > 1 else None
    executable = (
        ["node", str(PACKAGE / "build/wphx.js")] if argument is None else [str(Path(argument).resolve()) if os.sep in argument else argument]
    )
    temporary_parent = Path(os.environ.get("TMPDIR", "/tmp")).resolve()
    failures: list[str] = []

    def check(name: str, problems: list[str]) -> None:
        if problems:
            failures.append(name + ": " + "; ".join(problems))
            print(f"✗ {name}\n  " + "\n  ".join(problems), flush=True)
        else:
            print(f"✓ {name}", flush=True)

    with tempfile.TemporaryDirectory(prefix="wordpresshx-dev-php-probe-", dir=temporary_parent) as directory:
        scratch = Path(directory).resolve()
        log = scratch / "php-calls.log"
        log.touch()
        scan = scratch / "conf.d"
        scan.mkdir()
        (scan / "a.ini").write_text("; an ini file of the test\n")
        tools = php_tools(scratch / "tools", log, True)
        environment = {**os.environ, "PATH": str(tools) + os.pathsep + os.environ.get("PATH", ""), "PHP_INI_SCAN_DIR": os.pathsep + str(scan)}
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
        built = subprocess.run(executable + ["build"], cwd=project, env=environment, text=True, capture_output=True, check=False)
        if built.returncode != 0:
            raise SystemExit("wphx build failed:\n" + built.stdout + built.stderr)
        log.write_text("")
        spaced = False

        def save() -> None:
            nonlocal spaced
            old, new = ('"[" + title', '"[" +  title') if not spaced else ('"[" +  title', '"[" + title')
            spaced = not spaced
            warm.replace(kitchen, old, new)

        def quality_reasons(start: int, end: int) -> list[str]:
            return [
                str(value.get("payload", {}).get("reason", ""))
                for value in session.events[start:end + 1]
                if value.get("event") == "stage-completed" and value.get("stage") == "format-and-static-check"
            ]

        def step(name: str, edit, expected: int, reused: bool | None = None) -> None:
            before = len(session.events)
            edit()
            index = session.settle(before)
            problems = []
            if session.events[index].get("event") != "build-published":
                problems.append(f"expected build-published, got {session.events[index].get('event')}")
            if questions(log) != expected:
                problems.append(f"expected {expected} probe call(s), got {questions(log)}")
            if reused is not None:
                reasons = quality_reasons(before, index)
                if len(reasons) != 1 or (REUSED in reasons[0]) != reused:
                    problems.append(f"expected the stored result {'reused' if reused else 'not reused'}, got {reasons}")
            check(name, problems)

        session = warm.Session(executable, project, environment)
        try:
            ready = session.wait_for(lambda value: value.get("event") == "watch-ready", 0)
            problems = []
            if not any(value.get("event") == "build-published" for value in session.events[:ready]):
                problems.append("the first build did not publish")
            if questions(log) != 1:
                problems.append(f"expected 1 probe call, got {questions(log)}")
            reasons = quality_reasons(0, ready)
            if len(reasons) != 1 or REUSED not in reasons[0]:
                problems.append(f"expected the stored result of wphx build reused, got {reasons}")
            check("the first build asks php once and reuses the result of wphx build", problems)

            step("a save asks php no more", save, 1, True)
            step("a second save asks php no more", save, 1, True)

            def touch_php() -> None:
                stats = (tools / "php").stat()
                os.utime(tools / "php", ns=(stats.st_atime_ns, stats.st_mtime_ns + 2_000_000_000))
                save()

            step("a changed php binary is asked again", touch_php, 2, True)

            def add_ini() -> None:
                (scan / "b.ini").write_text("; another ini file\n")
                save()

            step("an ini file added to the scan directory is asked again and changes the key", add_ini, 3, False)
            step("a save after that asks php no more", save, 3)

            def rewrite_ini() -> None:
                (scan / "b.ini").write_text("; another ini file, rewritten\n")
                save()

            step("a rewritten ini file is asked again", rewrite_ini, 4)
        finally:
            status = session.stop()
            check("Ctrl-C stops wphx dev", [] if status == 130 else [f"wphx dev exited {status}"])

        # A `php` that is not the binary PHP reports: asked before every build.
        shutil.rmtree(tools)
        php_tools(tools, log, False)
        log.write_text("")
        session = warm.Session(executable, project, environment)
        try:
            session.wait_for(lambda value: value.get("event") == "watch-ready", 0)
            check("a wrapper php is asked for the first build", [] if questions(log) == 1 else [f"expected 1 probe call, got {questions(log)}"])
            step("a wrapper php is asked again for a save", save, 2)
            step("a wrapper php is asked again for a second save", save, 3)
        finally:
            status = session.stop()
            check("Ctrl-C stops the second wphx dev", [] if status == 130 else [f"wphx dev exited {status}"])
    if failures:
        raise SystemExit("dev PHP probe checks failed:\n" + "\n".join(failures))
    print("dev PHP probe checks passed")


if __name__ == "__main__":
    main()
