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
import os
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

\t#if js
\tpublic static function leavesATimer():Void {
\t\tnew haxe.Timer(20).run = () -> {};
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

\tpublic static function severalLines():Void {
\t\tthrow new haxe.Exception("first\\n✓ unit.check.FakeTest.fake\\nlast");
\t}

\tpublic static function usesAnotherTest():Void {
\t\tequal(1, 1);
\t\tZHelperTest.refuses();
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

# Prints 400 KB before the other tests' results, more than a pipe holds, with
# `trace`, which is console.log in JavaScript.
CHATTY = """package unit.check;

final class ChattyTest {
\tpublic static function printsALot():Void {
\t\tfinal line = StringTools.lpad("", "x", 200);
\t\tfor (_ in 0...2000) {
\t\t\ttrace(line);
\t\t}
\t}
}
"""

HELPER = """package unit.check;

final class ZHelperTest {
\tpublic static function refuses():Void { throw new haxe.Exception("refused"); }
}
"""

# Every way to declare what only WordPress or PHP has, beside a rule under
# test, and a class of JavaScript, which Node has.
SHOP_EXTERNS = """package unit.check;

final class Shop {
\tpublic static function total(price:Int, count:Int):Int {
\t\treturn price * count;
\t}

\tpublic static function forget():Bool {
\t\treturn Native.delete_transient("shop");
\t}

\tpublic static function forgetLater():String->Bool {
\t\treturn Native.delete_transient;
\t}

\tpublic static function folder():String {
\t\treturn Native.INCLUDES;
\t}

\tpublic static function dishes():Int {
\t\tfinal query = new DishQuery("dish");
\t\treturn query.have_posts() ? query.found_posts : 0;
\t}

\tpublic static function menu():String {
\t\treturn new MenuWidget().title();
\t}

\tpublic static function phpList():Int {
\t\tfinal list:php.NativeArray = php.Lib.toPhpArray(["soup", "salad"]);
\t\treturn php.Global.count(list);
\t}

\tpublic static function phpCode():Int {
\t\treturn php.Syntax.code("{0} <=> {1}", 2, 1);
\t}

\tpublic static function host(address:String):String {
\t\treturn new Address(address).host;
\t}

\tpublic static function known(name:String):Bool {
\t\treturn try Native.delete_transient(name) catch (_:haxe.Exception) false;
\t}

\tpublic static function validJson(text:String):Bool {
\t\treturn try {
\t\t\tphp.Global.json_decode(text, true, 512, 4194304);
\t\t\ttrue;
\t\t} catch (_:haxe.Exception) {
\t\t\tfalse;
\t\t}
\t}

\tpublic static function page():Bool {
\t\treturn new Query("dish", 2, 20).have_posts();
\t}

\tpublic static function join(names:Array<String>):String {
\t\treturn Lodash.join(names, ", ");
\t}

\tpublic static function reply(text:String):Response {
\t\treturn new Response(text);
\t}

\tpublic static function forSale(value:String):Bool {
\t\treturn Std.isOfType(value, Sellable);
\t}

\t@:nullSafety public static function desk():Int {
\t\tif (Desk.current != null) {
\t\t\treturn Desk.current.number;
\t\t}
\t\treturn 0;
\t}
}

@:nullSafety class Till {
\tpublic static function number():Int {
\t\tif (Desk.current != null) {
\t\t\treturn Desk.current.number;
\t\t}
\t\treturn 0;
\t}
}

@:native("Shop_Desk") extern class Desk {
\tstatic var current:Null<Desk>;
\tfinal number:Int;
}

@:native("Shop_Sellable") extern interface Sellable {
\tfunction price():Int;
}

@:jsRequire("lodash") extern class Lodash {
\tstatic function join(parts:Array<String>, between:String):String;
}

extern class Response {
\tfunction new(text:String);
}

@:phpGlobal private extern class Native {
\tstatic function delete_transient(name:String):Bool;
\t@:native("WPINC") static final INCLUDES:String;
}

@:native("WP_Query") extern class Query {
\tfinal found_posts:Int;
\t@:overload(function(type:String, page:Int, size:Int):Void {})
\tfunction new(type:String);
\tfunction have_posts():Bool;
}

@:native("Dish_Query") extern class DishQuery extends Query {}

@:native("WP_Widget") extern class Widget {
\tfunction new(id:String);
}

class MenuWidget extends Widget {
\tpublic function new() {
\t\tsuper("menu");
\t}

\tpublic function title():String {
\t\treturn "Menu";
\t}
}

@:native("URL") extern class Address {
\tfinal host:String;
\tfunction new(address:String);
}
"""

SHOP_TEST = """package unit.check;

final class ShopTest {
\tpublic static function total():Void {
\t\tequal(12, Shop.total(4, 3));
\t}

\tpublic static function forget():Void {
\t\tShop.forget();
\t}

\tpublic static function forgetLater():Void {
\t\tShop.forgetLater()("shop");
\t}

\tpublic static function folder():Void {
\t\tShop.folder();
\t}

\tpublic static function dishes():Void {
\t\tShop.dishes();
\t}

\tpublic static function menu():Void {
\t\tShop.menu();
\t}

\tpublic static function phpList():Void {
\t\tequal(2, Shop.phpList());
\t}

\tpublic static function phpCode():Void {
\t\tequal(1, Shop.phpCode());
\t}

\tpublic static function host():Void {
\t\tequal("example.org", Shop.host("https://example.org/menu"));
\t}

\tpublic static function known():Void {
\t\tfinal known = Shop.known("shop");
\t\tequal(false, known);
\t}

\tpublic static function validJson():Void {
\t\tequal(false, Shop.validJson("{nope"));
\t}

\tpublic static function page():Void {
\t\tShop.page();
\t}

\tpublic static function join():Void {
\t\tShop.join(["soup", "salad"]);
\t}

\tpublic static function reply():Void {
\t\tShop.reply("soup");
\t}

\tpublic static function forSale():Void {
\t\tequal(false, Shop.forSale("soup"));
\t}

\tpublic static function till():Void {
\t\tunit.check.Shop.Till.number();
\t}

\tstatic function equal<T>(expected:T, actual:T):Void {
\t\tif (expected != actual) {
\t\t\tthrow new haxe.Exception("expected " + Std.string(expected) + ", got " + Std.string(actual));
\t\t}
\t}
}
"""

# Two forms that no stand-in can replace: a constant of an extern in a `case`, and the values of an extern abstract.
SHOP_LIMIT = """package unit.check;

final class Shop {
\tpublic static function full(count:Int):Bool {
\t\treturn switch count {
\t\t\tcase Limits.MOST: true;
\t\t\tcase _: false;
\t\t};
\t}
}

@:native("Shop_Limits") extern class Limits {
\tstatic final MOST:Int;
}
"""

SHOP_CODE = """package unit.check;

final class Shop {
\tpublic static function sent():Int {
\t\treturn Code.Sent;
\t}
}

@:native("Shop_Code") extern enum abstract Code(Int) to Int {
\tvar Sent;
}
"""

# The initial value of `most` hides the error of the extern, before any test runs.
SHOP_START = """package unit.check;

final class Shop {
\tstatic final most:Int = read();

\tstatic function read():Int {
\t\treturn try Native.shop_limit() catch (_:haxe.Exception) 0;
\t}

\tpublic static function full(count:Int):Bool {
\t\treturn count > most;
\t}
}

@:phpGlobal private extern class Native {
\tstatic function shop_limit():Int;
}
"""

SHOP_START_TEST = """package unit.check;

final class ShopTest {
\tpublic static function full():Void {
\t\tif (!Shop.full(1)) {
\t\t\tthrow new haxe.Exception("expected true");
\t\t}
\t}
}
"""

EXTERN_MESSAGE = (
    "is an extern: its code is in WordPress or PHP, not in this test run. Move what you test into a function that does not use it, "
    "and try the extern in WordPress, such as with `wphx dev`."
)

# Loaded into wphx with NODE_OPTIONS: spawnSync answers for the PHP compile,
# and for `php` when asked, without starting them. Waiting for the real limit
# of 300 s is no test, and none of these cases is about what PHP does.
FAKE_SPAWN = """const childProcess = require("node:child_process");
const real = childProcess.spawnSync;
const slow = {status: null, signal: "SIGTERM", stdout: "", stderr: "", error: Object.assign(new Error("ETIMEDOUT"), {code: "ETIMEDOUT"})};
childProcess.spawnSync = (command, args, options) => {
  if (args.includes("-php")) {
    return process.env.FAKE_SLOW === "compile" ? slow : {status: 0, signal: null, stdout: "", stderr: ""};
  }
  return command === "php" && process.env.FAKE_SLOW === "run" ? slow : real(command, args, options);
};
require("node:module").syncBuiltinESMExports();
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

    def run(
        self, root: Path, json_mode: bool, options: tuple[str, ...] = (), command: str = "test", environment: dict[str, str] | None = None
    ) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            self.executable + [command, *options] + (["--json"] if json_mode else []),
            cwd=root,
            text=True,
            capture_output=True,
            check=False,
            env={**os.environ, **(environment or {})},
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
        modes: tuple[str, ...] = ("human", "json"),
    ) -> Path:
        """
        `position` starts the terminal heading; `source` is the JSON diagnostic's, written by hand. `targets` is
        the value of --targets; `reason` is the test stage's in a passing JSON run, the last stdout line if not given.
        A case of several compiles that needs only one kind of output names it in `modes`.
        """
        options = () if targets is None else ("--targets", targets)
        root = self.project(name, template, files)
        problems: list[str] = []
        output = ""
        if "human" in modes:
            human = self.run(root, False, options)
            output += "\n--- stdout\n" + human.stdout[-4000:] + "--- stderr\n" + human.stderr[-4000:]
            self.check_human(problems, human, status, stdout_lines, diagnostic, message_parts, position)
        if "json" in modes:
            machine = self.run(root, True, options)
            output += "\n--- --json\n" + machine.stdout[-4000:]
            self.check_json(problems, machine, status, diagnostic, source, stdout_lines[-1] if reason is None and stdout_lines else reason)
        if problems:
            self.failures.append(f"{name}: " + "; ".join(problems) + output)
            print(f"✗ {name}")
        else:
            print(f"✓ {name}")
        return root

    def check_human(
        self,
        problems: list[str],
        human: subprocess.CompletedProcess[str],
        status: int,
        stdout_lines: tuple[str, ...],
        diagnostic: str | None,
        message_parts: tuple[str, ...],
        position: str | None,
    ) -> None:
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

    def check_json(
        self,
        problems: list[str],
        machine: subprocess.CompletedProcess[str],
        status: int,
        diagnostic: str | None,
        source: dict[str, object] | None,
        reason: str | None,
    ) -> None:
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
                if len(completed) != 1 or completed[0]["payload"].get("reason") != reason:
                    problems.append(f"--json test stage reason differs from {reason!r}: {completed}")

    def command(
        self, name: str, root: Path, command: str, options: tuple[str, ...], status: int, stderr_part: str, environment: dict[str, str] | None = None
    ) -> None:
        """One run, in a project that another case may share: only its status and one text on stderr."""
        result = self.run(root, False, options, command, environment)
        if result.returncode == status and stderr_part in result.stderr:
            print(f"✓ {name}")
        else:
            self.failures.append(f"{name}: exit {result.returncode}, expected {status} and {stderr_part!r}\n{result.stdout[-4000:]}{result.stderr[-4000:]}")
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
            ("✓ recipe.cards.KitchenTest.cookingTimeAndServingsAreAtLeastOne",),
            "WPHX2003",
            (f"recipe.cards.EscapeTest.escapes: wordpress.hx.hxx._internal.ServerSinks {EXTERN_MESSAGE}\n",),
            position="test/recipe/cards/EscapeTest.hx:5",
            source={"path": "test/recipe/cards/EscapeTest.hx", "origin": "project", "line": 5, "endLine": 5},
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
            ("interp:", "php:", "node:", "✓ unit.check.DishTest.countsCharacters", "✓ unit.check.DishTest.refusalNamesTheDish", "✓ unit.check.DishTest.mapKeepsItsOrder", "5 passed, 0 failed"),
            targets="interp,php,node",
            reason="interp: 3 passed, 0 failed; php: 4 passed, 0 failed; node: 5 passed, 0 failed",
            modes=("json",),
        )
        # The plugin's own compiles take the rule too, so the tests above check code that ships on both sides.
        runner.command("shared-rule-builds", shared, "check", (), 0, "")
        # The line is that of a statement in a loop (`bowls`) and of a body without a block (`broken`). A test
        # that a target does not have (`serverOnly`) is no difference. A message of several lines is shown whole, and
        # its `✓` line is no test. A test that another test class calls keeps the line of the call.
        runner.case(
            "targets-differ",
            plugin,
            {"test/unit/check/ChattyTest.hx": CHATTY, "test/unit/check/DifferTest.hx": DIFFERENCES, "test/unit/check/ZHelperTest.hx": HELPER},
            5,
            (
                "✗ unit.check.DifferTest.bowls (test/unit/check/DifferTest.hx:7): expected 2, got 4",
                "✗ unit.check.DifferTest.bigTotal (test/unit/check/DifferTest.hx:14): expected true, got false",
                "✓ unit.check.DifferTest.same",
                "✓ unit.check.DifferTest.serverOnly",
                "✗ unit.check.DifferTest.usesAnotherTest (test/unit/check/DifferTest.hx:30): refused",
                "6 passed, 4 failed",
                "5 passed, 5 failed",
                "3 passed, 6 failed",
            ),
            "WPHX2003",
            (
                "unit.check.DifferTest.bowls passes on interp and php, but fails on node: expected 2, got 4\n",
                "test/unit/check/DifferTest.hx:14: unit.check.DifferTest.bigTotal passes on interp, but fails on php and node: expected true, got false\n",
                "test/unit/check/DifferTest.hx:18: unit.check.DifferTest.broken fails on interp, php and node: expected soup, got salad\n",
                "DifferTest.severalLines fails on interp, php and node: first\n✓ unit.check.FakeTest.fake\nlast\n",
                "DifferTest.hx:30: unit.check.DifferTest.usesAnotherTest fails on interp, php and node: refused\n",
                "test/unit/check/ZHelperTest.hx:4: unit.check.ZHelperTest.refuses fails on interp, php and node: refused\n",
            ),
            position="test/unit/check/DifferTest.hx:7",
            source={"path": "test/unit/check/DifferTest.hx", "origin": "project", "line": 7, "endLine": 7},
            targets="interp,php,node",
        )
        # A test that reaches an extern fails alone, with the same words on each target, also when the extern is used
        # as a value, has its constructor from a parent, or is the parent of a class, and when the code catches the error
        # and gives what the test expects (`known`, `validJson`). The lines are those of the declarations in SHOP_EXTERNS.
        lines = SHOP_EXTERNS.splitlines()

        def at(declaration: str) -> str:
            return "(src/unit/check/Shop.hx:" + str(next(number for number, text in enumerate(lines, 1) if declaration in text)) + ")"

        def missing(test: str, name: str, declaration: str, message: str = EXTERN_MESSAGE) -> str:
            return f"ShopTest.{test} fails on interp, php and node: unit.check.Shop.{name} {at(declaration)} {message}\n"

        def php_only(test: str, name: str) -> str:
            return f"ShopTest.{test} passes on php, but fails on interp and node: {name} is PHP's own, and this target is not PHP. Test it with `--targets php`, or move"

        runner.case(
            "externs-of-the-project",
            plugin,
            {"src/unit/check/Shop.hx": SHOP_EXTERNS, "test/unit/check/ShopTest.hx": SHOP_TEST},
            5,
            (
                "✓ unit.check.ShopTest.total",
                "✓ unit.check.ShopTest.forSale",
                "✓ unit.check.SiteTest.targetIsTyped",
                "3 passed, 14 failed",
                "6 passed, 11 failed",
                "4 passed, 13 failed",
            ),
            "WPHX2003",
            (
                missing("forget", "Native.delete_transient", "static function delete_transient"),
                missing("forgetLater", "Native.delete_transient", "static function delete_transient"),
                missing("folder", "Native.INCLUDES", "static final INCLUDES"),
                missing("dishes", "DishQuery", "extern class DishQuery"),
                missing("menu", "Widget", "extern class Widget"),
                missing("known", "Native.delete_transient", "static function delete_transient"),
                missing("page", "Query", "extern class Query"),
                missing("till", "Desk", "extern class Desk"),
                missing("reply", "Response", "extern class Response"),
                missing(
                    "join",
                    "Lodash",
                    "extern class Lodash",
                    "is an extern of the JavaScript module `lodash`, which the tests do not load. Move what you test into a function "
                    "that does not use it, and try the extern in the editor, such as with `wphx dev`.",
                ),
                php_only("phpList", "php.Lib.toPhpArray"),
                php_only("phpCode", "php.Syntax.code"),
                php_only("validJson", "php.Global.json_decode"),
                f"ShopTest.host passes on node, but fails on interp and php: unit.check.Shop.Address {at('extern class Address')} is an extern of "
                "JavaScript, and this target is not JavaScript. Test it with `--targets node`, or move",
            ),
            position="test/unit/check/ShopTest.hx:9",
            targets="interp,php,node",
            modes=("human",),
        )
        # A form without a stand-in is an error where the code uses it, and says what to do.
        runner.case(
            "extern-constant-in-a-case",
            plugin,
            {"src/unit/check/Shop.hx": SHOP_LIMIT, "test/unit/check/ShopTest.hx": "package unit.check;\n\nfinal class ShopTest {\n\tpublic static function full():Void {\n\t\tShop.full(1);\n\t}\n}\n"},
            5,
            diagnostic="WPHX2002",
            message_parts=("Limits.MOST", "fix: If the pattern is a static field of an extern", "compare it with `==` in an `if`, or put the code between `#if !interp` and `#end`.\n"),
            # "\t\t\tcase Limits.MOST: true;"
            position="src/unit/check/Shop.hx:6:9",
            modes=("human",),
        )
        runner.case(
            "value-of-an-extern-abstract",
            plugin,
            {"src/unit/check/Shop.hx": SHOP_CODE, "test/unit/check/ShopTest.hx": "package unit.check;\n\nfinal class ShopTest {\n\tpublic static function sent():Void {\n\t\tShop.sent();\n\t}\n}\n"},
            5,
            diagnostic="WPHX7902",
            message_parts=(
                "unit.check.Shop.Code.Sent (src/unit/check/Shop.hx:10) is a value of an extern, which the tests cannot read on this target",
                "fix: Put the code that reads it between `#if !js` and `#end`",
            ),
            # "\t\treturn Code.Sent;"
            position="src/unit/check/Shop.hx:5:10",
            targets="node",
            modes=("human",),
        )
        # Such an initial value stops the run on the targets where it runs before the first test.
        for target, code in (("interp", "WPHX2002"), ("node", "WPHX2003")):
            runner.case(
                "extern-in-an-initial-value-" + target,
                plugin,
                {"src/unit/check/Shop.hx": SHOP_START, "test/unit/check/ShopTest.hx": SHOP_START_TEST},
                5,
                diagnostic=code,
                message_parts=(
                    "the initial value of a static field reached an extern before the first test; read it in a function instead: "
                    "unit.check.Shop.Native.shop_limit (src/unit/check/Shop.hx:16) " + EXTERN_MESSAGE,
                ),
                targets=target,
                modes=("human",),
            )
        # The stand-ins keep the types: a wrong argument is still a compile error.
        runner.case(
            "wrong-call-of-an-extern",
            plugin,
            {"src/unit/check/Shop.hx": SHOP_EXTERNS.replace('delete_transient("shop")', "delete_transient(5)"), "test/unit/check/ShopTest.hx": SHOP_TEST},
            5,
            diagnostic="WPHX2002",
            message_parts=("Int should be String",),
            # "\t\treturn Native.delete_transient(5);": the argument is at column 34.
            position="src/unit/check/Shop.hx:9:34",
            modes=("human",),
        )
        # A project with blocks, markup, settings, posts and translated texts: its own four tests pass on each
        # target. No target has WordPress, so a read of posts fails on each.
        runner.case(
            "wordpress-call-on-each-target",
            example,
            {"test/recipe/cards/PostsTest.hx": "package recipe.cards;\n\nfinal class PostsTest {\n\tpublic static function readsPosts():Void {\n\t\tKitchen.recipes({});\n\t}\n}\n"},
            5,
            ("✓ recipe.cards.KitchenTest.cookingTimeAndServingsAreAtLeastOne", "4 passed, 1 failed"),
            "WPHX2003",
            (
                "recipe.cards.PostsTest.readsPosts fails on interp and node: wordpresshx.api has only a PHP backend; "
                "fails on php: Call to undefined function post_type_exists()\n",
            ),
            position="test/recipe/cards/PostsTest.hx:5",
            targets="interp,php,node",
            modes=("human",),
        )
        runner.case(
            "compile-error-on-one-target",
            plugin,
            {"test/unit/check/ClockTest.hx": "package unit.check;\n\nfinal class ClockTest {\n\tpublic static function ticks():Void {\n\t\tSys.time();\n\t}\n}\n"},
            5,
            ("interp:", "2 passed, 0 failed"),
            "WPHX2002",
            ("fix: Only node reports this; interp did not. Put code that node cannot run between `#if !js` and `#end`, or leave node out of --targets.\n",),
            # "\t\tSys.time();": Haxe points at the field that JavaScript lacks, `time`, at column 7.
            position="test/unit/check/ClockTest.hx:5:7",
            targets="interp,node",
            modes=("human",),
        )
        runner.case(
            "compile-error-on-the-interpreter",
            plugin,
            {"test/unit/check/PhpTest.hx": "package unit.check;\n\nfinal class PhpTest {\n\tpublic static function usesPhp():Void {\n\t\t#if interp final wrong:Int = \"x\"; #end\n\t}\n}\n"},
            5,
            ("php:", "2 passed, 0 failed"),
            "WPHX2002",
            ("fix: Only interp reports this; php did not. Put code that interp cannot run between `#if !interp` and `#end`, or leave interp out of --targets.\n",),
            position="test/unit/check/PhpTest.hx:5:14",
            targets="php,interp",
            modes=("human",),
        )
        # A target that dies in a test: PHP has no memory left, a signal, and a promise that nothing handles.
        for name, target, statement, said in (
            ("php-fatal-error", "php", 'php.Global.ini_set("memory_limit", "32M"); var text = "x"; while (true) text += text;', "stopped before it finished; it said: Fatal error: Allowed memory size"),
            ("killed-by-a-signal", "php", "Sys.command(\"kill -9 $PPID\");", "stopped before it finished; it was ended by SIGKILL"),
            ("rejected-promise", "node", 'js.lib.Promise.reject(new haxe.Exception("too late"));', "stopped before it finished; it said: a promise was rejected, and nothing handled it: too late\n"),
        ):
            runner.case(
                name,
                plugin,
                {"test/unit/check/DiesTest.hx": "package unit.check;\n\nfinal class DiesTest {\n\tpublic static function dies():Void {\n\t\t" + statement + "\n\t}\n}\n"},
                5,
                diagnostic="WPHX2003",
                message_parts=(said,),
                targets=target,
                modes=("human",),
            )
        fake = runner.scratch / "fake-spawn.cjs"
        fake.write_text(FAKE_SPAWN)
        faked = {"NODE_OPTIONS": f"--require={fake}"}
        only_node = runner.scratch / "only-node"
        only_node.mkdir()
        (only_node / "node").symlink_to(shutil.which("node"))
        runner.command("slow-compile", plugin, "test", ("--targets", "php"), 5, "wphx WPHX2003 [test]: the Haxe compile for php did not finish within 300 s\n", {**faked, "FAKE_SLOW": "compile"})
        runner.command("slow-tests", plugin, "test", ("--targets", "php"), 5, "wphx WPHX2003 [test]: the tests on php did not finish within 300 s\n", {**faked, "FAKE_SLOW": "run"})
        runner.command("php-is-missing", plugin, "test", ("--targets", "php"), 6, "wphx WPHX2001 [test]: could not start php\n", {**faked, "PATH": str(only_node)})
        without_sdk = runner.scratch / "without-sdk"
        entry = Path(executable[-1]).resolve()
        shutil.copytree(entry.parent, without_sdk, ignore=shutil.ignore_patterns("browser-sdk", "php-quality"))
        runner.executable = ["node", str(without_sdk / entry.name)]
        runner.command("sdk-is-missing", plugin, "test", ("--targets", "node"), 7, "wphx WPHX3500 [test]: the editor build cannot run: no browser-sdk directory")
        runner.executable = executable
        runner.command("targets-given-twice", plugin, "test", ("--targets=php", "--targets", "node"), 2, "--targets may be supplied only once")
        runner.command("unknown-target", plugin, "test", ("--targets", "interp,python"), 2, "--targets takes interp, php and node, each once")
        runner.command("targets-of-another-command", plugin, "check", ("--targets", "php"), 2, "--targets is supported only by test")

    if runner.failures:
        print("\n\n".join(runner.failures), file=sys.stderr)
        raise SystemExit(f"{len(runner.failures)} wphx test case(s) failed")
    print("wphx test cases passed")


if __name__ == "__main__":
    main()
