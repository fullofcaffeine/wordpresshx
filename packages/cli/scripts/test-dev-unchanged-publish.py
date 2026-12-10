#!/usr/bin/env python3
"""Check that `wphx dev` publishes nothing, and asks for no reload, when a save leaves the generation as it was.

Run it after `npm --prefix packages/cli run build`:

    python3 packages/cli/scripts/test-dev-unchanged-publish.py [<wphx executable>]

The default executable is packages/cli/build/wphx.js, run with node.
CI runs this script in the dev-warm lane of the haxe job and in the
node-range job. After its own checks it runs those of
test-dev-comment-saves.py: which saves `wphx dev` does not compile at all.

A comment or whitespace change in a Haxe file changes the source, so `wphx dev`
builds again (unless only the text of line comments changed), but the
generated plugin is usually the same bytes. After each
rebuild, `wphx dev` compares what it built with the live generation:

- the same plugin files, ZIP, plan and emission record: it writes nothing,
  reports `build-published` with the reason `unchanged` and the live manifest
  digest, and asks for no reload;
- the same plugin files, but another plan (an added comment line moves the
  source positions the plan records): it publishes, but asks for no reload,
  since WordPress would load the same files;
- other plugin files: it publishes and asks for a reload.

The files that record a build's inputs (the effective inputs with the source
fingerprint, the reproducibility report beside the ZIP, the PHP quality report
and the ownership manifest) then still name the inputs of the generation
`wphx dev` last published, until its next publish or a `wphx build`.

The test makes a plugin with a hook callback with `wphx new plugin` and runs
`wphx dev --services=none --json` in it. With no services, a reload that
would be requested shows as the stage-skipped `watching` event "published
generation has no admitted reload adapter"; a build that needs no reload says
"no reload" instead. The steps, with what each must do, written by hand:

1. whitespace added inside a comment: unchanged, no file under
   build/wordpress or dist rewritten (same bytes and modification times).
   Only a line comment's text changed, so wphx dev compiles nothing and the
   outcome carries the detail `comments-only` (test-dev-comment-saves.py);
2. that comment's text rewritten in place: the same;
3. a space added after the code of a line: compiled (no detail), unchanged,
   nothing rewritten;
4. a comment line added: published with a new manifest, no reload; the
   plugin folder's files are not rewritten; the plan is;
5. a code change in the callback: published, with a reload; its PHP file
   and the private runtime manifest, which lists each runtime file's digest,
   changed;
6. that space removed again: compiled, unchanged; then `wphx dev` stops, and
   `wphx build` rewrites the effective inputs, which step 6 left as step 5
   wrote them, and leaves the plugin folder's bytes as they were.
"""

from __future__ import annotations

import json
import os
import subprocess
import sys
import tempfile
from importlib import import_module
from pathlib import Path

SCRIPT_DIRECTORY = Path(__file__).resolve().parent
sys.path.insert(0, str(SCRIPT_DIRECTORY))
warm = import_module("test-warm-server")

PACKAGE = SCRIPT_DIRECTORY.parent
SLUG = "unchanged-check"
SOURCE = Path("src/unchanged/check")
OUTPUT = Path("build/wordpress")
PLUGIN = OUTPUT / SLUG
PLAN = OUTPUT / ".wphx/plugin-plan.json"
EFFECTIVE_INPUTS = OUTPUT / ".wphx/effective-inputs.json"
RELOAD_ADAPTER = "published generation has no admitted reload adapter"
UNCHANGED_NO_RELOAD = "nothing was published: the generation equals the live one; no reload"
RECORDS_NO_RELOAD = "the plugin files did not change, only the build records; no reload"

SITE = """package unchanged.check;

import wordpresshx.WordPress;

final class Site {
\tpublic static final definition = WordPress.plugin({hooks: [Hook.filter(Hooks.theTitle, Kitchen.label)]});
}
"""

KITCHEN = """package unchanged.check;

// note 0
final class Kitchen {
\tpublic static function label(title:String):String {
\t\treturn "[" + title + "]";
\t}
}
"""


def files(root: Path) -> dict[str, tuple[bytes, int]]:
    """Each file below `root`: its bytes and modification time in nanoseconds."""
    return {
        path.relative_to(root).as_posix(): (path.read_bytes(), path.stat().st_mtime_ns) for path in sorted(root.rglob("*")) if path.is_file()
    }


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

    with tempfile.TemporaryDirectory(prefix="wordpresshx-dev-unchanged-", dir=temporary_parent) as directory:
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
        session = warm.Session(executable, project, dict(os.environ))

        def save(edit) -> tuple[dict[str, object], list[str]]:
            """Run `edit`; return the build's outcome and the reasons of the `watching` stages skipped after it."""
            before = len(session.events)
            edit()
            index = session.settle(before)
            # The reload decision follows the outcome; wait until the step's last event has arrived.
            session.wait_for(lambda value: value.get("event") == "stage-skipped" and value.get("stage") == "watching", index)
            reasons = [
                str(value.get("payload", {}).get("reason", ""))
                for value in session.events[index:]
                if value.get("event") == "stage-skipped" and value.get("stage") == "watching"
            ]
            return session.events[index], reasons

        def payload(outcome: dict[str, object]) -> dict[str, object]:
            value = outcome.get("payload")
            return value if isinstance(value, dict) else {}

        try:
            ready = session.wait_for(lambda value: value.get("event") == "watch-ready", 0)
            published = [value for value in session.events[:ready] if value.get("event") == "build-published"]
            if len(published) != 1:
                raise SystemExit(f"the first build of wphx dev did not publish: {session.events[-10:]}")
            live = str(payload(published[0]).get("manifestDigest"))

            def unchanged_step(name: str, edit, comments_only: bool) -> None:
                before_output, before_dist = files(project / OUTPUT), files(project / "dist")
                start = len(session.events)
                outcome, reasons = save(edit)
                problems = []
                compiled = any(value.get("event") == "stage-started" and value.get("stage") == "haxe-typing-and-plan" for value in session.events[start:])
                if comments_only and (compiled or payload(outcome).get("detail") != "comments-only"):
                    problems.append(f"expected no compile and the detail comments-only, got compiled={compiled} {payload(outcome).get('detail')}")
                if not comments_only and (not compiled or "detail" in payload(outcome)):
                    problems.append(f"expected a compile without a detail, got compiled={compiled} {payload(outcome).get('detail')}")
                if outcome.get("event") != "build-published" or payload(outcome).get("reason") != "unchanged":
                    problems.append(f"expected build-published with the reason unchanged, got {outcome.get('event')} {payload(outcome).get('reason')}")
                if payload(outcome).get("manifestDigest") != live:
                    problems.append("the reported manifest is not the live one")
                if reasons != [UNCHANGED_NO_RELOAD]:
                    problems.append(f"expected only the reason {UNCHANGED_NO_RELOAD!r}, got {reasons}")
                if files(project / OUTPUT) != before_output or files(project / "dist") != before_dist:
                    problems.append("a file under build/wordpress or dist was written")
                check(name, problems)

            unchanged_step(
                "whitespace inside a comment compiles nothing, publishes nothing and asks for no reload",
                lambda: warm.replace(kitchen, "// note 0", "//  note 0"),
                True,
            )
            unchanged_step(
                "a comment rewritten in place compiles nothing, publishes nothing and asks for no reload",
                lambda: warm.replace(kitchen, "//  note 0", "// note 1"),
                True,
            )
            unchanged_step(
                "a space after code compiles, publishes nothing and asks for no reload",
                lambda: warm.replace(kitchen, "final class Kitchen {\n", "final class Kitchen { \n"),
                False,
            )

            plugin_before, plan_before = files(project / PLUGIN), (project / PLAN).read_bytes()
            outcome, reasons = save(lambda: warm.replace(kitchen, "// note 1\n", "// note 1\n// note 2\n"))
            problems = []
            if outcome.get("event") != "build-published" or payload(outcome).get("reason") == "unchanged":
                problems.append(f"expected a publish, got {outcome.get('event')} {payload(outcome).get('reason')}")
            if payload(outcome).get("manifestDigest") == live:
                problems.append("the manifest did not change")
            if reasons != [RECORDS_NO_RELOAD]:
                problems.append(f"expected only the reason {RECORDS_NO_RELOAD!r}, got {reasons}")
            if files(project / PLUGIN) != plugin_before:
                problems.append("a file of the plugin folder was written")
            if (project / PLAN).read_bytes() == plan_before:
                problems.append("the plan, whose source positions moved, was not published")
            check("an added comment line publishes the plan, not the plugin files, and asks for no reload", problems)
            live = str(payload(outcome).get("manifestDigest"))

            plugin_before = files(project / PLUGIN)
            outcome, reasons = save(lambda: warm.replace(kitchen, 'return "[" + title + "]";', 'return "(" + title + ")";'))
            problems = []
            if outcome.get("event") != "build-published" or payload(outcome).get("reason") == "unchanged":
                problems.append(f"expected a publish, got {outcome.get('event')} {payload(outcome).get('reason')}")
            if payload(outcome).get("manifestDigest") == live:
                problems.append("the manifest did not change")
            if reasons != [RELOAD_ADAPTER]:
                problems.append(f"expected only the reload decision {RELOAD_ADAPTER!r}, got {reasons}")
            changed = sorted(path for path, (data, _) in files(project / PLUGIN).items() if plugin_before.get(path, (None, 0))[0] != data)
            # The callback's PHP file, and the private runtime manifest that lists each runtime file's digest.
            if sorted(Path(path).name for path in changed) != ["Kitchen.php", "runtime-manifest.v2.json"]:
                problems.append(f"expected only the callback's PHP file and the runtime manifest to change, got {changed}")
            check("a code change publishes and asks for a reload", problems)
            live = str(payload(outcome).get("manifestDigest"))

            inputs_before = (project / EFFECTIVE_INPUTS).read_bytes()
            unchanged_step("that space removed compiles and publishes nothing", lambda: warm.replace(kitchen, "final class Kitchen { \n", "final class Kitchen {\n"), False)
            problems = [] if (project / EFFECTIVE_INPUTS).read_bytes() == inputs_before else ["the effective inputs were rewritten"]
            check("the effective inputs keep naming the last published source", problems)
        finally:
            status = session.stop()
            check("Ctrl-C stops wphx dev", [] if status == 130 else [f"wphx dev exited {status}"])

        plugin_before, inputs_before = files(project / PLUGIN), (project / EFFECTIVE_INPUTS).read_bytes()
        built = subprocess.run(executable + ["build", "--json"], cwd=project, text=True, capture_output=True, check=False, timeout=900)
        problems = [] if built.returncode == 0 else [f"wphx build exited {built.returncode}: {built.stderr.strip()[:1500]}"]
        if (project / EFFECTIVE_INPUTS).read_bytes() == inputs_before:
            problems.append("wphx build did not rewrite the effective inputs")
        if {path: data for path, (data, _) in files(project / PLUGIN).items()} != {path: data for path, (data, _) in plugin_before.items()}:
            problems.append("wphx build changed the plugin folder's bytes")
        fingerprints = [
            json.loads(line).get("payload", {}).get("fingerprint")
            for line in built.stdout.splitlines()
            if line.startswith("{") and json.loads(line).get("event") == "build-published"
        ]
        if len(fingerprints) != 1 or fingerprints[0] not in (project / EFFECTIVE_INPUTS).read_text(encoding="utf-8"):
            problems.append(f"the effective inputs do not hold the fingerprint wphx build published: {fingerprints}")
        check("wphx build afterwards rewrites the effective inputs and keeps the plugin's bytes", problems)
    if failures:
        raise SystemExit("unchanged publish checks failed:\n" + "\n".join(failures))
    print("unchanged publish checks passed")


if __name__ == "__main__":
    main()
    # A dedicated CI step would be cleaner; until the workflow has one, this script's step runs it.
    import_module("test-dev-comment-saves").main()
