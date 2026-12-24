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
tracks in examples/first-vertical, which has a markup package. The cases with
`targets` run `wphx test --targets`, so they need PHP, and for `node` the
browser SDK beside the executable (scripts/scaffold/expose-browser-sdk.sh). Each JSON run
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

# A rule that both halves of a plugin call: the route's handler, which ships as
# PHP, and the sidebar, which ships as JavaScript. It counts the characters by
# code point, so an emoji is one character on each target.
DISH_NAME = """package unit.check;

/** The plugin's rule for the name of a dish. */
final class DishName {
\tpublic static function valid(name:String):Bool {
\t\tvar characters = 0;
\t\tfor (_ in new haxe.iterators.StringIteratorUnicode(name)) {
\t\t\tcharacters++;
\t\t}
\t\treturn characters >= 3 && characters <= 40;
\t}

\t/** What the page and the sidebar both show for a name that is not valid. */
\tpublic static function refusal(name:String):String {
\t\treturn wordpresshx.I18n.tr('$name needs 3 to 40 characters');
\t}
}
"""

DISH_ROUTE = """package unit.check;

typedef DishAnswer = {
\tfinal valid:Bool;
}

final class DishRoute {
\tpublic static function check(name:String):DishAnswer {
\t\treturn {valid: DishName.valid(name)};
\t}
}
"""

DISH_PANEL = """package unit.check.editor;

final class DishPanel {
\tpublic static function render():ReactNode {
\t\tfinal name = useState("");
\t\treturn <p>{DishName.valid(name.value) ? name.value : DishName.refusal(name.value)}</p>;
\t}
}
"""

SHARED_SITE = """package unit.check;

import unit.check.editor.*;
import wordpresshx.WordPress;

final class Site {
\tpublic static final definition = WordPress.plugin({
\t\tname: "Unit Check",
\t\troutes: [Rest.get("/dish/{name}", Public, DishRoute.check)],
\t\teditor: [Editor.sidebar(DishPanel.render, {title: "Dish"})]
\t});
}
"""

# `mapKeepsItsOrder` holds only for the compilers that ship: Genes, which
# compiles the editor, uses JavaScript's own Map, and Haxe's own JavaScript
# would give 2,10,b,a. The interpreter has another order, so it has no such test.
DISH_TEST = """package unit.check;

final class DishTest {
\tpublic static function countsCharacters():Void {
\t\tequal(true, DishName.valid("Pho"));
\t\tequal(false, DishName.valid("🍜🍜"));
\t\tequal(true, DishName.valid("🍜🍜🍜"));
\t}

\tpublic static function refusalNamesTheDish():Void {
\t\tequal("🍜 needs 3 to 40 characters", DishName.refusal("🍜"));
\t}

\t#if (php || js)
\tpublic static function mapKeepsItsOrder():Void {
\t\tfinal prices:Map<String, Int> = [];
\t\tfor (key in ["b", "10", "2", "a"]) {
\t\t\tprices[key] = 1;
\t\t}
\t\tequal("b,10,2,a", [for (key in prices.keys()) key].join(","));
\t}
\t#end

\tstatic function equal<T>(expected:T, actual:T):Void {
\t\tif (expected != actual) {
\t\t\tthrow new haxe.Exception("expected " + Std.string(expected) + ", got " + Std.string(actual));
\t\t}
\t}
}
"""

# What the targets give, from the languages themselves: Haxe's interpreter and
# its PHP count code points, JavaScript counts UTF-16 units; the interpreter
# wraps an Int at 32 bits, PHP and JavaScript do not.
DIFFERENCES = """package unit.check;

final class DifferTest {
\tpublic static function bowls():Void {
\t\tequal(3, "Pho".length);
\t\tfor (bowls in ["🍜🍜"]) {
\t\t\tequal(2, bowls.length);
\t\t}
\t}

\tpublic static function bigTotal():Void {
\t\tfinal most = Std.parseInt("2147483647") ?? 0;
\t\t#if php Sys.print("no line end: "); #end
\t\tequal(true, most + 1 < 0);
\t}

\tpublic static function broken():Void
\t\tequal("soup", "salad");

\tpublic static function same():Void {
\t\tequal(4, 2 + 2);
\t}

\t#if !js
\tpublic static function serverOnly():Void {
\t\tequal(true, Sys.time() > 0);
\t}
\t#end

\tstatic function equal<T>(expected:T, actual:T):Void {
\t\tif (expected != actual) {
\t\t\tthrow new haxe.Exception("expected " + Std.string(expected) + ", got " + Std.string(actual));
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

    def run(self, root: Path, json_mode: bool, options: tuple[str, ...] = (), command: str = "test") -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            self.executable + [command, *options] + (["--json"] if json_mode else []),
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
        targets: str | None = None,
        reason: str | None = None,
    ) -> Path:
        """
        `position` starts the terminal heading; `source` is the JSON diagnostic's, written by hand. `targets` is
        the value of --targets; `reason` is the test stage's in a passing JSON run, the last stdout line if not given.
        """
        options = () if targets is None else ("--targets", targets)
        root = self.project(name, template, files)
        human = self.run(root, False, options)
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

        machine = self.run(root, True, options)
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
                expected = stdout_lines[-1] if reason is None else reason
                if len(completed) != 1 or completed[0]["payload"].get("reason") != expected:
                    problems.append(f"--json test stage reason differs from {expected!r}: {completed}")
        if problems:
            self.failures.append(
                f"{name}: " + "; ".join(problems) + "\n--- stdout\n" + human.stdout + "--- stderr\n" + human.stderr
            )
            print(f"✗ {name}")
        else:
            print(f"✓ {name}")
        return root

    def command(self, name: str, root: Path, command: str, options: tuple[str, ...], status: int, stderr_part: str) -> None:
        """A run of another command, or one that stops before the test stage: only its status and one text on stderr."""
        result = self.run(root, False, options, command)
        if result.returncode == status and stderr_part in result.stderr:
            print(f"✓ {name}")
        else:
            self.failures.append(f"{name}: exit {result.returncode}, expected {status} and {stderr_part!r}\n{result.stdout}{result.stderr}")
            print(f"✗ {name}")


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

        # One rule, called by a route and by the editor, passes on each target.
        shared = runner.case(
            "targets-agree",
            plugin,
            {
                "src/unit/check/Site.hx": SHARED_SITE,
                "src/unit/check/DishName.hx": DISH_NAME,
                "src/unit/check/DishRoute.hx": DISH_ROUTE,
                "src/unit/check/editor/DishPanel.hx": DISH_PANEL,
                "test/unit/check/DishTest.hx": DISH_TEST,
            },
            0,
            ("interp:", "php:", "node:", "✓ unit.check.DishTest.countsCharacters", "✓ unit.check.DishTest.refusalNamesTheDish", "✓ unit.check.DishTest.mapKeepsItsOrder", "4 passed, 0 failed"),
            targets="interp,php,node",
            reason="interp: 3 passed, 0 failed; php: 4 passed, 0 failed; node: 4 passed, 0 failed",
        )
        # The plugin's own compiles take the rule too, so the tests above check code that ships on both sides.
        runner.command("shared-rule-builds", shared, "check", (), 0, "")
        # The line is that of a statement in a loop (`bowls`) and of a body without a block (`broken`). A test
        # that a target does not have (`serverOnly`) is no difference.
        runner.case(
            "targets-differ",
            plugin,
            {"test/unit/check/DifferTest.hx": DIFFERENCES},
            5,
            (
                "✗ unit.check.DifferTest.bowls (test/unit/check/DifferTest.hx:7): expected 2, got 4",
                "✗ unit.check.DifferTest.bigTotal (test/unit/check/DifferTest.hx:14): expected true, got false",
                "✓ unit.check.DifferTest.same",
                "✓ unit.check.DifferTest.serverOnly",
                "5 passed, 1 failed",
                "4 passed, 2 failed",
                "2 passed, 3 failed",
            ),
            "WPHX2003",
            (
                "unit.check.DifferTest.bowls passes on interp and php, but fails on node: expected 2, got 4\n",
                "test/unit/check/DifferTest.hx:14: unit.check.DifferTest.bigTotal passes on interp, but fails on php and node: expected true, got false\n",
                "test/unit/check/DifferTest.hx:18: unit.check.DifferTest.broken fails on interp, php and node: expected soup, got salad\n",
            ),
            position="test/unit/check/DifferTest.hx:7",
            source={"path": "test/unit/check/DifferTest.hx", "origin": "project", "line": 7, "endLine": 7},
            targets="interp,php,node",
        )
        # A project with blocks, markup, settings, posts and translated texts: its own five tests pass on each
        # target. No target has WordPress, so a read of posts fails on each.
        runner.case(
            "wordpress-call-on-each-target",
            example,
            {"test/recipe/cards/PostsTest.hx": "package recipe.cards;\n\nfinal class PostsTest {\n\tpublic static function readsPosts():Void {\n\t\tKitchen.drafts();\n\t}\n}\n"},
            5,
            ("✓ recipe.cards.KitchenTest.labelRecipeChangesOnlyRecipeTitles", "5 passed, 1 failed"),
            "WPHX2003",
            (
                "recipe.cards.PostsTest.readsPosts fails on interp and node: wordpresshx.api has only a PHP backend; "
                "fails on php: Call to undefined function post_type_exists()\n",
            ),
            position="test/recipe/cards/PostsTest.hx:5",
            source={"path": "test/recipe/cards/PostsTest.hx", "origin": "project", "line": 5, "endLine": 5},
            targets="interp,php,node",
        )
        runner.case(
            "compile-error-on-one-target",
            plugin,
            {"test/unit/check/ClockTest.hx": "package unit.check;\n\nfinal class ClockTest {\n\tpublic static function ticks():Void {\n\t\tSys.time();\n\t}\n}\n"},
            5,
            ("interp:", "2 passed, 0 failed"),
            "WPHX2002",
            ("fix: The compile for node reports this, and those before it did not.",),
            position="test/unit/check/ClockTest.hx:5:7",
            # "\t\tSys.time();": Haxe points at the field that JavaScript lacks, `time`, columns 7 to 10.
            source={"path": "test/unit/check/ClockTest.hx", "origin": "project", "line": 5, "column": 7, "endLine": 5, "endColumn": 11},
            targets="interp,node",
        )
        runner.command("unknown-target", plugin, "test", ("--targets", "interp,python"), 2, "--targets takes interp, php and node, each once")
        runner.command("targets-of-another-command", plugin, "check", ("--targets", "php"), 2, "--targets is supported only by test")

    if runner.failures:
        print("\n\n".join(runner.failures), file=sys.stderr)
        raise SystemExit(f"{len(runner.failures)} wphx test case(s) failed")
    print("wphx test cases passed")


if __name__ == "__main__":
    main()
