#!/usr/bin/env python3
"""Check that `wphx dev` checks its tools once, and again only when what they depend on changes.

Run it after `npm --prefix packages/cli run build`:

    python3 packages/cli/scripts/test-dev-doctor.py [<wphx executable>]

The default executable is packages/cli/build/wphx.js, run with node.
CI runs this script in the dev-saves lane of the haxe job and in the
node-range job.

Before every build, wphx runs the checks of `wphx doctor`: `haxe`, `npm` and
`lix` on PATH must report the versions the project lock requires (each is
started with `--version`), and the published files must still be the bytes
wphx owns. Installed with npm, each of the three tools is a Node program, so
their three calls cost 0.6-1.1 s on a busy machine. `wphx dev` runs the
version checks for its first build and keeps a passing result; it runs them
again only when the project lock, the `.haxerc` that the Lix `haxe` shim
reads, PATH, or one of the three tools changes. The owned-file check still
runs before every build.

The test puts on PATH a `haxe`, an `npm` and a `lix` that record each call and
run the real tool (`haxe` is a link to a `haxeshim.js`, so that wphx dev still
takes it for the Lix shim). It makes a plugin with `wphx new plugin`, runs
`wphx dev --services=none --json` in it, and counts the `--version` calls of
each tool after each step:

1. the first build publishes: one call of each tool;
2. two comment saves publish: no more calls;
3. `.haxerc` is rewritten with the same Haxe version but other bytes: one more
   call of each. The build then stops (build-retained), because `.haxerc` no
   longer holds the bytes the project pins for it;
4. `.haxerc` is restored: one more call of each, since the result wphx kept
   was made with the `.haxerc` of step 3, and the build publishes;
5. a published plugin file is changed by hand, then a comment is saved: no
   more calls, and the build stops with WPHX1200, the owned-file check of the
   doctor; the file is restored and a comment saved: it publishes, still
   without a call;
6. a report in dist/ is deleted, then a comment is saved: the report is there
   again, although the plugin itself did not change.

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
SLUG = "doctor-check"
SITE = Path("src/doctor/check/Site.hx")
PLUGIN_FILE = Path("build/wordpress") / SLUG / f"{SLUG}.php"
TOOLS = ("haxe", "npm", "lix")
# The same Haxe version as the scaffold's `.haxerc`, written on one line.
REWRITTEN_HAXERC = '{"version": "4.3.7", "resolveLibs": "scoped"}\n'


def tools(directory: Path, log: Path) -> Path:
    """`haxe` (a link to a `haxeshim.js`), `npm` and `lix`: each records its name and arguments in `log`, then runs the real tool."""
    real_lix = shutil.which("lix")
    real_npm = shutil.which("npm")
    if real_lix is None or real_npm is None or not (Path(real_lix).parent / "haxe").exists():
        raise SystemExit("the dev doctor check requires lix, its haxe shim and npm on PATH")
    real = {"haxe": Path(real_lix).parent / "haxe", "npm": Path(real_npm), "lix": Path(real_lix)}
    directory.mkdir()
    for tool in TOOLS:
        script = directory / ("haxeshim.js" if tool == "haxe" else tool)
        script.write_text(
            "#!/bin/sh\n"
            f'printf \'%s %s\\n\' {tool} "$*" >>{shlex.quote(str(log))}\n'
            f'exec {shlex.quote(str(real[tool]))} "$@"\n'
        )
        script.chmod(0o755)
    (directory / "haxe").symlink_to(directory / "haxeshim.js")
    haxelib = Path(real_lix).parent / "haxelib"
    if haxelib.exists():
        (directory / "haxelib").symlink_to(haxelib)
    return directory


def version_calls(log: Path) -> dict[str, int]:
    lines = log.read_text(encoding="utf-8").splitlines()
    return {tool: lines.count(f"{tool} --version") for tool in TOOLS}


def counts(haxe: int) -> dict[str, int]:
    return {tool: haxe for tool in TOOLS}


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

    with tempfile.TemporaryDirectory(prefix="wordpresshx-dev-doctor-", dir=temporary_parent) as directory:
        scratch = Path(directory).resolve()
        log = scratch / "tool-calls.log"
        log.touch()
        environment = {**os.environ, "PATH": str(tools(scratch / "tools", log)) + os.pathsep + os.environ.get("PATH", "")}
        (scratch / "dev").mkdir()
        created = subprocess.run(
            executable + ["new", "plugin", SLUG, "--project", str(scratch / "dev")],
            env=environment,
            text=True,
            capture_output=True,
            check=False,
        )
        if created.returncode != 0:
            raise SystemExit("wphx new plugin failed:\n" + created.stdout + created.stderr)
        project = scratch / "dev" / SLUG
        warm.replace(project / SITE, "final class Site {", "// note 0\nfinal class Site {")
        log.write_text("")
        notes = 0
        session = warm.Session(executable, project, environment)

        def step(name: str, edit, outcome: str, expected: dict[str, int], code: str | None = None) -> None:
            before = len(session.events)
            edit()
            index = session.settle(before)
            problems = []
            if session.events[index].get("event") != outcome:
                problems.append(f"expected {outcome}, got {session.events[index].get('event')}")
            if code is not None:
                codes = [
                    value["payload"]["diagnostic"].get("code")
                    for value in session.events[before:index + 1]
                    if value.get("event") == "diagnostic" and value.get("status") == "failed"
                ]
                if codes != [code]:
                    problems.append(f"expected the failure {code}, got {codes}")
            if version_calls(log) != expected:
                problems.append(f"expected --version calls {expected}, got {version_calls(log)}")
            check(name, problems)

        def comment() -> None:
            nonlocal notes
            notes += 1
            warm.replace(project / SITE, f"// note {notes - 1}", f"// note {notes}")

        try:
            ready = session.wait_for(lambda value: value.get("event") == "watch-ready", 0)
            problems = []
            if not any(value.get("event") == "build-published" for value in session.events[:ready]):
                problems.append("the first build did not publish")
            if version_calls(log) != counts(1):
                problems.append(f"expected --version calls {counts(1)}, got {version_calls(log)}")
            check("the first build checks each tool once", problems)

            step("a comment save checks no tool again", comment, "build-published", counts(1))
            step("a second comment save checks no tool again", comment, "build-published", counts(1))

            haxerc = project / ".haxerc"
            original = haxerc.read_bytes()
            step(
                "a rewritten .haxerc checks each tool again, then the build stops on its unpinned bytes",
                lambda: warm.write(haxerc, REWRITTEN_HAXERC),
                "build-retained",
                counts(2),
            )
            step("the restored .haxerc checks each tool again and publishes", lambda: warm.save(haxerc, original), "build-published",
                 counts(3))

            plugin_file = project / PLUGIN_FILE
            published = plugin_file.read_bytes()

            def tamper() -> None:
                plugin_file.write_bytes(published + b"// changed by hand\n")
                comment()

            step("a published file changed by hand stops the next build with WPHX1200, without a tool check", tamper, "build-retained",
                 counts(3), "WPHX1200")

            def restore() -> None:
                plugin_file.write_bytes(published)
                comment()

            step("the restored file publishes again, without a tool check", restore, "build-published", counts(3))

            record = project / "dist/wordpress-hx-build.json"

            def delete() -> None:
                record.unlink()
                comment()

            step("a save writes a deleted file again, also one that the plugin does not need", delete, "build-published", counts(3))
            check("the deleted file is back", [] if record.is_file() else [f"{record.name} is not there"])
        finally:
            status = session.stop()
            check("Ctrl-C stops wphx dev", [] if status == 130 else [f"wphx dev exited {status}"])
    if failures:
        raise SystemExit("dev doctor checks failed:\n" + "\n".join(failures))
    print("dev doctor checks passed")


if __name__ == "__main__":
    main()
