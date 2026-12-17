#!/usr/bin/env python3
"""Check how `wphx test` reports each kind of result.

Run it after `npm --prefix packages/cli run build`:

    python3 packages/cli/scripts/test-wphx-test.py [<wphx executable>]

The default executable is packages/cli/build/wphx.js, run with node. CI runs
this script in the cli lane of the haxe job, after the README quick start,
with the wphx that the quick start builds.

Each case copies a fresh project into a temporary directory, adds or removes
test modules, runs `wphx test`, and compares the exit status, the diagnostic
code and stage, and the lines that matter with values written here by hand
from ADR-016's exit codes and from the Haxe source of the case. Two projects
are used: a plugin that `wphx new plugin` creates, and a copy of the files Git
tracks in examples/first-vertical, which has a markup package. Each JSON run
must also pass `validate_cli_run` of scripts/project-cli/test-contract.py:
every event passes the repository's closed validator for
schemas/cli-event.schema.json, no string in it may hold an absolute path, the
home folder or the test's temporary folder (ADR-016), and the run starts with
command-started and ends with command-completed and the process's exit status.
"""

from __future__ import annotations

import importlib.util
import json
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

PACKAGE = Path(__file__).resolve().parents[1]
REPOSITORY = PACKAGE.parents[1]
EXAMPLE = REPOSITORY / "examples/first-vertical"

THROWS_IN_STATIC_INITIALIZER = """package unit.check;

final class TableTest {
\tstatic final table:Array<Int> = build();

\tstatic function build():Array<Int> {
\t\tthrow new haxe.Exception("static init failed");
\t}

\tpublic static function usesTable():Void {
\t\tif (table.length != 0) {
\t\t\tthrow new haxe.Exception("table is not empty");
\t\t}
\t}
}
"""

# A static initializer that prints a trace (on stdout, with a position of its
# own) before it throws: the diagnostic points at the throw, not at the trace.
TRACES_THEN_THROWS = """package unit.check;

final class TraceTest {
\tstatic final table:Array<Int> = build();

\tstatic function build():Array<Int> {
\t\ttrace("building the table");
\t\tthrow new haxe.Exception("static init failed");
\t}

\tpublic static function usesTable():Void {
\t\tif (table.length != 0) {
\t\t\tthrow new haxe.Exception("table is not empty");
\t\t}
\t}
}
"""


def load_contract():
    spec = importlib.util.spec_from_file_location("project_cli_contract", REPOSITORY / "scripts/project-cli/test-contract.py")
    if spec is None or spec.loader is None:
        raise SystemExit("cannot load scripts/project-cli/test-contract.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


class Runner:
    def __init__(self, executable: list[str], scratch: Path) -> None:
        self.executable = executable
        self.scratch = scratch
        self.contract = load_contract()
        self.validator = self.contract.ClosedSchemaValidator(json.loads((REPOSITORY / "schemas/cli-event.schema.json").read_text()))
        # Folders of this machine that no JSON event may name.
        self.machine_roots = (str(Path.home()), str(scratch))
        self.failures: list[str] = []
        self.plugin = scratch / "template-plugin"
        self.example = scratch / "template-example"
        created = subprocess.run(
            executable + ["new", "plugin", "unit-check", "--project", str(scratch)],
            text=True,
            capture_output=True,
            check=False,
        )
        if created.returncode != 0:
            raise SystemExit("wphx new plugin failed:\n" + created.stdout + created.stderr)
        (scratch / "unit-check").rename(self.plugin)
        tracked = subprocess.run(
            ["git", "-C", str(REPOSITORY), "ls-files", "-z", "--", "examples/first-vertical"],
            capture_output=True,
            check=True,
        ).stdout.decode().split("\0")
        for relative in filter(None, tracked):
            target = self.example / Path(relative).relative_to("examples/first-vertical")
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(REPOSITORY / relative, target)

    def project(self, name: str, template: Path, files: dict[str, str | None]) -> Path:
        root = self.scratch / name
        shutil.copytree(template, root)
        for relative, source in files.items():
            path = root / relative
            if source is None:
                path.unlink()
            else:
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_text(source)
        return root

    def run(self, root: Path, json_mode: bool) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            self.executable + ["test"] + (["--json"] if json_mode else []),
            cwd=root,
            text=True,
            capture_output=True,
            check=False,
            timeout=600,
        )

    def case(
        self,
        name: str,
        template: Path,
        files: dict[str, str | None],
        status: int,
        stdout_lines: tuple[str, ...] = (),
        diagnostic: str | None = None,
        message_parts: tuple[str, ...] = (),
        position: str | None = None,
        source: dict[str, object] | None = None,
    ) -> None:
        """`position` starts the terminal heading; `source` is the JSON diagnostic's, written by hand."""
        root = self.project(name, template, files)
        human = self.run(root, False)
        problems: list[str] = []
        if human.returncode != status:
            problems.append(f"exit {human.returncode}, expected {status}")
        lines = human.stdout.splitlines()
        for line in stdout_lines:
            if line not in lines:
                problems.append(f"stdout lacks the line {line!r}")
        if diagnostic is None:
            if human.stderr.strip():
                problems.append("unexpected stderr")
        else:
            # A compile error starts with its position, `path:line:column: `.
            heading = ("" if position is None else position + ": ") + f"wphx {diagnostic} [test]: "
            if not human.stderr.startswith(heading):
                problems.append(f"stderr does not start with {heading!r}")
            for part in message_parts:
                if part not in human.stderr:
                    problems.append(f"stderr lacks {part!r}")

        machine = self.run(root, True)
        if machine.returncode != status:
            problems.append(f"--json exit {machine.returncode}, expected {status}")
        events = []
        for number, line in enumerate(machine.stdout.splitlines(), 1):
            try:
                events.append(json.loads(line))
            except json.JSONDecodeError as error:
                problems.append(f"--json line {number} is not JSON: {error}")
        try:
            self.contract.validate_cli_run(events, self.validator, exit_code=machine.returncode, machine_roots=self.machine_roots)
        except self.contract.ContractError as error:
            problems.append(f"--json is not a valid cli-event run: {error}")
            events = []
        if events:
            last = events[-1]
            if last["event"] != "command-completed" or last["payload"].get("exitCode") != status:
                problems.append(f"--json does not end with command-completed exitCode {status}")
            diagnostics = [event["payload"]["diagnostic"]["code"] for event in events if event["event"] == "diagnostic"]
            if diagnostics != ([] if diagnostic is None else [diagnostic]):
                problems.append(f"--json diagnostics {diagnostics}, expected {[] if diagnostic is None else [diagnostic]}")
            sources = [event["payload"]["diagnostic"].get("source") for event in events if event["event"] == "diagnostic"]
            if diagnostic is not None and sources != [source]:
                problems.append(f"--json diagnostic source {sources}, expected {[source]}")
            if diagnostic is None:
                completed = [event for event in events if event["event"] == "stage-completed" and event["stage"] == "test"]
                if len(completed) != 1 or completed[0]["payload"].get("reason") != stdout_lines[-1]:
                    problems.append(f"--json test stage reason differs from {stdout_lines[-1]!r}")
        if problems:
            self.failures.append(
                f"{name}: " + "; ".join(problems) + "\n--- stdout\n" + human.stdout + "--- stderr\n" + human.stderr
            )
            print(f"✗ {name}")
        else:
            print(f"✓ {name}")


def main() -> None:
    executable = [sys.argv[1]] if len(sys.argv) > 1 else ["node", str(PACKAGE / "build/wphx.js")]
    with tempfile.TemporaryDirectory(prefix="wordpresshx-wphx-test-") as directory:
        runner = Runner(executable, Path(directory).resolve())
        plugin = runner.plugin
        example = runner.example
        site_test = "test/unit/check/SiteTest.hx"

        runner.case("passing", plugin, {}, 0, ("✓ unit.check.SiteTest.targetIsTyped", "1 passed, 0 failed"))
        # A test that ends the process must not count as a passing run.
        runner.case(
            "exit-zero",
            plugin,
            {"test/unit/check/AExitTest.hx": "package unit.check;\n\nfinal class AExitTest {\n\tpublic static function exits():Void {\n\t\tSys.exit(0);\n\t}\n}\n"},
            5,
            diagnostic="WPHX2003",
            message_parts=("the test run stopped before it finished",),
        )
        runner.case(
            "exit-three-after-a-test",
            plugin,
            {"test/unit/check/ZExitTest.hx": "package unit.check;\n\nfinal class ZExitTest {\n\tpublic static function exits():Void {\n\t\tSys.exit(3);\n\t}\n}\n"},
            5,
            ("✓ unit.check.SiteTest.targetIsTyped",),
            "WPHX2003",
            ("the test run stopped before it finished",),
        )
        runner.case(
            "compile-error",
            plugin,
            {"test/unit/check/TypeTest.hx": "package unit.check;\n\nfinal class TypeTest {\n\tpublic static function mistyped():Void {\n\t\tfinal count:Int = \"three\";\n\t}\n}\n"},
            5,
            diagnostic="WPHX2002",
            message_parts=("String should be Int",),
            position="test/unit/check/TypeTest.hx:5:3",
            # "\t\tfinal count:Int = \"three\";": the declaration takes columns 3 to 28.
            source={"path": "test/unit/check/TypeTest.hx", "origin": "project", "line": 5, "column": 3, "endLine": 5, "endColumn": 29},
        )
        runner.case(
            "static-initializer-throws",
            plugin,
            {"test/unit/check/TableTest.hx": THROWS_IN_STATIC_INITIALIZER},
            5,
            diagnostic="WPHX2002",
            message_parts=("Uncaught exception static init failed",),
            position="test/unit/check/TableTest.hx:7:3",
            # Haxe positions an uncaught exception at the throw keyword, columns 3 to 7.
            source={"path": "test/unit/check/TableTest.hx", "origin": "project", "line": 7, "column": 3, "endLine": 7, "endColumn": 8},
        )
        runner.case(
            "static-initializer-traces-then-throws",
            plugin,
            {"test/unit/check/TraceTest.hx": TRACES_THEN_THROWS},
            5,
            diagnostic="WPHX2002",
            message_parts=("Uncaught exception static init failed",),
            position="test/unit/check/TraceTest.hx:8:3",
            source={"path": "test/unit/check/TraceTest.hx", "origin": "project", "line": 8, "column": 3, "endLine": 8, "endColumn": 8},
        )
        runner.case(
            "no-test-module",
            plugin,
            {site_test: None},
            5,
            diagnostic="WPHX2004",
            message_parts=("the test roots (test) contain no *Test.hx module",),
        )
        runner.case(
            "class-without-tests",
            plugin,
            {site_test: "package unit.check;\n\nfinal class SiteTest {\n\tstatic function helper():Void {}\n}\n"},
            5,
            ("0 passed, 0 failed",),
            "WPHX2003",
            ("no tests",),
        )
        # 20 000 lines of 100 characters: more than Node's default 1 MiB output buffer.
        runner.case(
            "large-output",
            plugin,
            {"test/unit/check/ChattyTest.hx": "package unit.check;\n\nfinal class ChattyTest {\n\tpublic static function printsALot():Void {\n\t\tfinal line = StringTools.lpad(\"\", \"x\", 100);\n\t\tfor (_ in 0...20000) {\n\t\t\tSys.println(line);\n\t\t}\n\t}\n}\n"},
            0,
            ("✓ unit.check.ChattyTest.printsALot", "✓ unit.check.SiteTest.targetIsTyped", "2 passed, 0 failed"),
        )
        runner.case(
            "markup-call-from-outside",
            example,
            {"test/recipe/cards/IntroTest.hx": "package recipe.cards;\n\nfinal class IntroTest {\n\tpublic static function rendersIntro():Void {\n\t\trecipe.cards.markup.SettingsIntro.render({footer: \"Serves four\", showTime: true});\n\t}\n}\n"},
            5,
            diagnostic="WPHX7701",
            message_parts=(
                "`recipe.cards.IntroTest` uses `recipe.cards.markup.SettingsIntro` of the markup package "
                "`recipe.cards.markup`, which the plugin's other code cannot use.",
                "fix: Use `recipe.cards.markup.SettingsIntro` only in a `WordPress.plugin` registration, or move what this "
                "code needs out of `recipe.cards.markup`.",
            ),
            position="test/recipe/cards/IntroTest.hx:5:3",
            # The error is at the field access recipe.cards.markup.SettingsIntro.render, columns 3 to 42.
            source={"path": "test/recipe/cards/IntroTest.hx", "origin": "project", "line": 5, "column": 3, "endLine": 5, "endColumn": 43},
        )
        runner.case(
            "test-class-in-markup-package",
            example,
            {"test/recipe/cards/markup/SettingsIntroTest.hx": "package recipe.cards.markup;\n\nfinal class SettingsIntroTest {\n\tpublic static function plainLogic():Void {}\n}\n"},
            5,
            diagnostic="WPHX2004",
            message_parts=("test/recipe/cards/markup/SettingsIntroTest.hx", "markup package recipe.cards.markup"),
            # A failure that names a file and no place in it.
            source={"path": "test/recipe/cards/markup/SettingsIntroTest.hx", "origin": "project"},
        )
        runner.case(
            "sdk-extern-call",
            example,
            {"test/recipe/cards/EscapeTest.hx": "package recipe.cards;\n\nfinal class EscapeTest {\n\tpublic static function escapes():Void {\n\t\twordpress.hx.hxx._internal.ServerSinks.text(\"<b>\");\n\t}\n}\n"},
            5,
            diagnostic="WPHX2002",
            message_parts=("wordpress.hx.hxx._internal.ServerSinks.text", "has no body on the Haxe interpreter"),
        )
        # The SDK owns the wordpresshx package, so a project module may not replace the runner.
        runner.case(
            "project-module-shadows-runner",
            plugin,
            {"test/wordpresshx/TestRunner.hx": "package wordpresshx;\n\nclass TestRunner {\n\tstatic function main():Void {}\n}\n"},
            6,
            diagnostic="WPHX3302",
            message_parts=("project source may not shadow the packaged WordPressHx compile-time API", "test/wordpresshx/TestRunner.hx"),
            source={"path": "test/wordpresshx/TestRunner.hx", "origin": "project"},
        )

    if runner.failures:
        print("\n\n".join(runner.failures), file=sys.stderr)
        raise SystemExit(f"{len(runner.failures)} wphx test case(s) failed")
    print("wphx test cases passed")


if __name__ == "__main__":
    main()
