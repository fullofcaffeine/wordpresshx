#!/usr/bin/env python3
"""Check that wphx reports a Haxe error at its real file, line and column.

Run it after `npm --prefix packages/cli run build`:

    python3 packages/cli/scripts/test-diagnostic-positions.py [<wphx executable>]

The default executable is packages/cli/build/wphx.js, run with node.
`scripts/examples/test-quick-start.sh` runs this script with the wphx it
builds and links.

First, the parser on its own: the Haxe interpreter runs
test/haxe-report/src/haxereport/PrintReports.hx, which reads hand-written
Haxe 4.3 output (notes, multi-line messages, `lines a-b`, a positionless
error, codes in messages, generated and external files), and its output must
equal test/haxe-report/expected/reports.txt.

Then ten real compiles, each a `wphx check` that fails, run once with
`--json` and once for a terminal:

- a type error in a project file, with Haxe's note about the argument;
- an error that the WordPress.plugin macro reports (an inline hook callback),
  with that check's own code, problem and fix;
- a WordPress.plugin check with its own code (an http updateUri): the
  diagnostic's `code` is that code, `problem` its problem, its only
  remediation the check's fix, `reference` the README's entry for the code,
  and `errors` the error with its code and fix, in JSON and on the terminal;
- two errors with codes, from a project macro that stands in for a check
  reporting several: each prints its own fix under it on the terminal, and
  `errors` carries both;
- a parse error;
- a project macro's warning of two lines, then its error at another place;
- an override whose note points into Haxe's standard library;
- code that only the private PHP compile sees (WPHX5200);
- an error in the editor package, which Genes compiles;
- code in the markup package that reflaxe.php refuses.

The first eight change files of a plugin that `wphx new plugin` creates; the
last two add a module the test owns to a copy of the files Git tracks in
examples/first-vertical (the editor case also imports it in RecipeEditor.hx,
after the package line), so edits to the example cannot move them.
Each expected position is written here by hand from the source line the case
writes (Haxe counts columns from 1, in code points, a tab as one column, and
the end column is the one after the range). The JSON diagnostic must carry
that position in `source`, and its notes their own positions, pass the closed
validator for schemas/cli-event.schema.json and the path rules of
scripts/project-cli/test-contract.py (no absolute path: a standard-library
file is `<haxe-std>/...`), and the terminal output must be exactly the
hand-written lines, which start with `path:line:column:`; there, a file
outside the project keeps its absolute path.
"""

from __future__ import annotations

import importlib.util
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

PACKAGE = Path(__file__).resolve().parents[1]
REPOSITORY = PACKAGE.parents[1]
EXAMPLE = REPOSITORY / "examples/first-vertical"
STAGE = "haxe-typing-and-plan"
FIX = "  fix: Fix the reported Haxe source error and rerun the command."
MARKUP_FIX = "  fix: Fix the reported Haxe source error; code in the markup package must be code reflaxe.php compiles."

SITE_HEADER = "package pos.check;\n\nimport wordpresshx.WordPress;\n\nfinal class Site {\n"

# (case, project, file, source change, expected source, expected stderr lines)
TYPE_ERROR = SITE_HEADER + (
    "\tpublic static final definition = WordPress.plugin();\n"
    "\n"
    "\tstatic function count():Null<Int> {\n"
    "\t\treturn Std.parseInt(42);\n"
    "\t}\n"
    "}\n"
)
MACRO_ERROR = SITE_HEADER + (
    "\tpublic static final definition = WordPress.plugin({hooks: [Hook.action(Hooks.init, Site.ping)]});\n"
    "\n"
    "\tpublic static inline function ping():Void {}\n"
    "}\n"
)
CODED_ERROR = SITE_HEADER + (
    '\tpublic static final definition = WordPress.plugin({updateUri: "http://updates.example.com/pos-check/"});\n'
    "}\n"
)
TWO_CHECKS = SITE_HEADER + (
    "\tpublic static final definition = WordPress.plugin();\n"
    "\n"
    "\tstatic function use():Void {\n"
    "\t\tTwice.refuse(1, 2);\n"
    "\t}\n"
    "}\n"
)
# Stands in for a check of the project API that reports several errors and goes
# on typing (Context.reportError), as the block wrapper root rule does.
TWICE_MACRO = (
    "package pos.check;\n"
    "\n"
    "import haxe.macro.Context;\n"
    "import haxe.macro.Expr;\n"
    "\n"
    "final class Twice {\n"
    "\tpublic static macro function refuse(first:Expr, second:Expr):Expr {\n"
    '\t\tContext.reportError("WPHX7006: `WordPress.plugin` sets `hooks` twice. Fix: Remove one of the two `hooks` fields.", first.pos);\n'
    '\t\tContext.reportError("WPHX7011: `WordPress.plugin` sets `restNamespace` but declares no routes. Fix: Remove `restNamespace`.", second.pos);\n'
    "\t\treturn macro null;\n"
    "\t}\n"
    "}\n"
)
CHECK_REFERENCE = "https://github.com/fullofcaffeine/wordpresshx/blob/main/packages/cli/README.md#"
PARSE_ERROR = SITE_HEADER + (
    "\tpublic static final definition = WordPress.plugin();\n"
    "\n"
    "\tstatic function broken():Void {\n"
    "\t\tvar count = ;\n"
    "\t}\n"
    "}\n"
)
WARNING_THEN_ERROR = SITE_HEADER + (
    "\tpublic static final definition = WordPress.plugin();\n"
    "\n"
    "\tstatic function use():Void {\n"
    "\t\tChecks.check(42);\n"
    "\t}\n"
    "}\n"
)
CHECKS_MACRO = (
    "package pos.check;\n"
    "\n"
    "import haxe.macro.Context;\n"
    "import haxe.macro.Expr;\n"
    "\n"
    "final class Checks {\n"
    "\tpublic static macro function check(value:Expr):Expr {\n"
    '\t\tContext.warning("the value is checked\\nat compile time", value.pos);\n'
    '\t\tContext.error("check refuses every value", Context.currentPos());\n'
    "\t\treturn macro null;\n"
    "\t}\n"
    "}\n"
)
STD_OVERRIDE = SITE_HEADER + (
    "\tpublic static final definition = WordPress.plugin();\n"
    "}\n"
    "\n"
    "class Names extends haxe.ds.StringMap<Int> {\n"
    "\toverride public function get(key:String):Null<String> {\n"
    "\t\treturn null;\n"
    "\t}\n"
    "}\n"
)
PHP_ONLY_ERROR = SITE_HEADER + (
    "\tpublic static final definition = WordPress.plugin({hooks: [Hook.action(Hooks.init, Site.start)]});\n"
    "\n"
    "\tpublic static function start():Void {\n"
    "\t\t#if php\n"
    '\t\tfinal count:Int = "three";\n'
    "\t\t#end\n"
    "\t}\n"
    "}\n"
)
PRIVATE_FIXES = [
    "  fix: Keep each hook callback and route handler a public static Haxe method with the documented types, then rebuild.",
    "  fix: If the bounded stock closure changed, migrate the behavior to the native compiler instead of weakening isolation.",
]
# The editor and markup cases add a module the test owns to a copy of Recipe
# Cards, so that edits to the example's own files cannot move the expected
# positions.
EDITOR_PROBE = (
    "package recipe.cards.editor;\n"
    "\n"
    "/** Written by test-diagnostic-positions.py: an error that only the editor compile (Genes) types. */\n"
    "final class PositionProbe {\n"
    "\tpublic static function minutes():String {\n"
    "\t\tfinal minutes:String = 25;\n"
    "\t\treturn minutes;\n"
    "\t}\n"
    "}\n"
)
MARKUP_PROBE = (
    "package recipe.cards.markup;\n"
    "\n"
    "/** Written by test-diagnostic-positions.py: code in the markup package that reflaxe.php refuses. */\n"
    "final class PositionProbe {\n"
    "\tpublic static function loud(dish:String):String {\n"
    "\t\treturn dish.toUpperCase();\n"
    "\t}\n"
    "}\n"
)


def line_matches(line: str, expected: str | re.Pattern[str]) -> bool:
    """An exact line, or a pattern whose group is the absolute path of Haxe's standard library (it holds StdTypes.hx)."""
    if isinstance(expected, str):
        return line == expected
    match = expected.fullmatch(line)
    return match is not None and (Path(match.group(1)) / "StdTypes.hx").is_file()


def load_contract():
    spec = importlib.util.spec_from_file_location("project_cli_contract", REPOSITORY / "scripts/project-cli/test-contract.py")
    if spec is None or spec.loader is None:
        raise SystemExit("cannot load scripts/project-cli/test-contract.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def check_parser() -> None:
    printed = subprocess.run(
        [
            "haxe",
            "-cp",
            str(PACKAGE / "src"),
            "-cp",
            str(PACKAGE / "test/haxe-report/src"),
            "-main",
            "haxereport.PrintReports",
            "--interp",
        ],
        text=True,
        capture_output=True,
        check=False,
    )
    expected = (PACKAGE / "test/haxe-report/expected/reports.txt").read_text(encoding="utf-8")
    if printed.returncode != 0 or printed.stdout != expected:
        raise SystemExit(f"HaxeReport read the hand-written output differently:\n{printed.stdout}{printed.stderr}")
    print("✓ parser: hand-written Haxe output")


class Checks:
    def __init__(self, executable: list[str], scratch: Path) -> None:
        self.executable = executable
        self.contract = load_contract()
        schema = json.loads((REPOSITORY / "schemas/cli-event.schema.json").read_text())
        self.validator = self.contract.ClosedSchemaValidator(schema)
        self.failures: list[str] = []
        created = subprocess.run(
            executable + ["new", "plugin", "pos-check", "--project", str(scratch)],
            text=True,
            capture_output=True,
            check=False,
        )
        if created.returncode != 0:
            raise SystemExit("wphx new plugin failed:\n" + created.stdout + created.stderr)
        self.plugin = scratch / "pos-check"
        self.example = scratch / "example"
        tracked = subprocess.run(
            ["git", "-C", str(REPOSITORY), "ls-files", "-z", "--", "examples/first-vertical"],
            capture_output=True,
            check=True,
        ).stdout.decode().split("\0")
        for relative in filter(None, tracked):
            target = self.example / Path(relative).relative_to("examples/first-vertical")
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(REPOSITORY / relative, target)

    def check(self, root: Path) -> tuple[subprocess.CompletedProcess[str], subprocess.CompletedProcess[str]]:
        runs = []
        for flags in (["--json"], []):
            runs.append(
                subprocess.run(
                    self.executable + ["check"] + flags,
                    cwd=root,
                    text=True,
                    capture_output=True,
                    check=False,
                    timeout=600,
                )
            )
        return runs[0], runs[1]

    def case(
        self,
        name: str,
        root: Path,
        relative: str,
        source: str,
        expected_source: dict[str, object],
        expected_stderr: list[str | re.Pattern[str]],
        *,
        expected_notes: list[dict[str, object]] | None = None,
        expected_remediations: list[str] | None = None,
        expected_fields: dict[str, object] | None = None,
        extra_files: dict[str, str] | None = None,
        code: str = "WPHX2002",
        stage: str = STAGE,
    ) -> None:
        """`expected_stderr` lines are exact text, or a pattern for a line that holds a machine's absolute path."""
        written = {root / relative: source} | {root / name_: text for name_, text in (extra_files or {}).items()}
        originals = {path: path.read_text(encoding="utf-8") if path.exists() else None for path in written}
        for path, text in written.items():
            path.write_text(text, encoding="utf-8")
        try:
            json_run, human_run = self.check(root)
        finally:
            for path, text in originals.items():
                if text is None:
                    path.unlink()
                else:
                    path.write_text(text, encoding="utf-8")
        problems: list[str] = []
        events = [json.loads(line) for line in json_run.stdout.splitlines() if line.startswith("{")]
        diagnostics = [event for event in events if event.get("event") == "diagnostic"]
        if json_run.returncode != 6:
            problems.append(f"wphx check --json exited {json_run.returncode}, expected 6")
        if len(diagnostics) != 1:
            problems.append(f"expected one diagnostic event, found {len(diagnostics)}")
        else:
            event = diagnostics[0]
            diagnostic = event["payload"]["diagnostic"]
            try:
                self.validator.validate(event)
                for located in [diagnostic["source"]] + [note["source"] for note in diagnostic.get("notes", []) if "source" in note]:
                    self.contract.validate_diagnostic_source(located)
            except Exception as error:  # the contract module's ContractError
                problems.append(f"the diagnostic event fails the schema or the path rules: {error}")
            if event["stage"] != stage or diagnostic["code"] != code:
                problems.append(f"diagnostic is {diagnostic['code']} at {event['stage']}, expected {code} at {stage}")
            if diagnostic.get("source") != expected_source:
                problems.append(f"source is {diagnostic.get('source')!r}, expected {expected_source!r}")
            if expected_notes is not None and diagnostic.get("notes") != expected_notes:
                problems.append(f"notes are {diagnostic.get('notes')!r}, expected {expected_notes!r}")
            if expected_remediations is not None and diagnostic.get("remediations") != expected_remediations:
                problems.append(f"remediations are {diagnostic.get('remediations')!r}, expected {expected_remediations!r}")
            for field, value in (expected_fields or {}).items():
                if diagnostic.get(field) != value:
                    problems.append(f"{field} is {diagnostic.get(field)!r}, expected {value!r}")
        if human_run.returncode != 6:
            problems.append(f"wphx check exited {human_run.returncode}, expected 6")
        lines = human_run.stderr.splitlines()
        if len(lines) != len(expected_stderr) or not all(
            line_matches(line, expected) for line, expected in zip(lines, expected_stderr)
        ):
            problems.append(f"terminal output is {lines!r}, expected {expected_stderr!r}")
        if problems:
            self.failures.append(name + ": " + "; ".join(problems))
            print(f"✗ {name}")
        else:
            print(f"✓ {name}")

    def run(self) -> None:
        site = "src/pos/check/Site.hx"
        # Line 9 is "\t\treturn Std.parseInt(42);": 42 takes columns 23 and 24.
        self.case(
            "a type error in a project file",
            self.plugin,
            site,
            TYPE_ERROR,
            {"path": site, "origin": "project", "line": 9, "column": 23, "endLine": 9, "endColumn": 25},
            [
                f"{site}:9:23: wphx WPHX2002 [{STAGE}]: Int should be String",
                "  ... For function argument 'x'",
                FIX,
            ],
            expected_notes=[
                {
                    "message": "For function argument 'x'",
                    "source": {"path": site, "origin": "project", "line": 9, "column": 23, "endLine": 9, "endColumn": 25},
                }
            ],
        )
        # Line 6: Site.ping starts after one tab and 83 characters, at column 85. An inline callback is refused by its
        # own check (PluginErrors.CallbackModifier): its code, its problem and its fix replace WPHX2002 and the generic fix.
        ping = {"path": site, "origin": "project", "line": 6, "column": 85, "endLine": 6, "endColumn": 94}
        ping_problem = "`Hook.action` callback `pos.check.Site.ping` is `inline`, so the generated PHP cannot call it by its name."
        ping_fix = "Remove `inline` from the declaration of `pos.check.Site.ping`."
        self.case(
            "a WordPress.plugin macro error",
            self.plugin,
            site,
            MACRO_ERROR,
            ping,
            [f"{site}:6:85: wphx WPHX7028 [{STAGE}]: {ping_problem}", f"  fix: {ping_fix}"],
            code="WPHX7028",
            expected_remediations=[ping_fix],
            expected_fields={
                "problem": ping_problem,
                "reference": CHECK_REFERENCE + "wphx7028",
                "errors": [
                    {
                        "message": f"WPHX7028: {ping_problem} Fix: {ping_fix}",
                        "code": "WPHX7028",
                        "problem": ping_problem,
                        "fix": ping_fix,
                        "reference": CHECK_REFERENCE + "wphx7028",
                        "source": ping,
                    }
                ],
            },
        )
        # A check of the project API with a stable code (wordpresshx._internal.PluginErrors): the diagnostic takes
        # its code, its problem, its fix as the only remediation, and the README's entry for the code. Line 6: the
        # URI literal starts after one tab and 62 characters, at column 64, and its closing quote is column 102.
        uri = {"path": site, "origin": "project", "line": 6, "column": 64, "endLine": 6, "endColumn": 103}
        problem = "`updateUri` is `http://updates.example.com/pos-check/`, which does not start with `https://`."
        fix = "Set `updateUri` to `https://updates.example.com/pos-check/`."
        self.case(
            "a WordPress.plugin check with its own code and fix",
            self.plugin,
            site,
            CODED_ERROR,
            uri,
            [f"{site}:6:64: wphx WPHX7009 [{STAGE}]: {problem}", f"  fix: {fix}"],
            code="WPHX7009",
            expected_remediations=[fix],
            expected_fields={
                "problem": problem,
                "reference": CHECK_REFERENCE + "wphx7009",
                "errors": [
                    {
                        "message": f"WPHX7009: {problem} Fix: {fix}",
                        "code": "WPHX7009",
                        "problem": problem,
                        "fix": fix,
                        "reference": CHECK_REFERENCE + "wphx7009",
                        "source": uri,
                    }
                ],
            },
        )
        # Two errors with codes: each shows its own problem and fix under it, the second with its code, and the JSON
        # carries both. Line 9 is "\t\tTwice.refuse(1, 2);": 1 is column 16 and 2 is column 19.
        first = {"path": site, "origin": "project", "line": 9, "column": 16, "endLine": 9, "endColumn": 17}
        second = {"path": site, "origin": "project", "line": 9, "column": 19, "endLine": 9, "endColumn": 20}
        self.case(
            "two check errors, each with its own fix",
            self.plugin,
            site,
            TWO_CHECKS,
            first,
            [
                f"{site}:9:16: wphx WPHX7006 [{STAGE}]: `WordPress.plugin` sets `hooks` twice.",
                "  fix: Remove one of the two `hooks` fields.",
                f"{site}:9:19: WPHX7011: `WordPress.plugin` sets `restNamespace` but declares no routes.",
                "  fix: Remove `restNamespace`.",
            ],
            code="WPHX7006",
            expected_remediations=["Remove one of the two `hooks` fields."],
            expected_fields={
                "problem": "`WordPress.plugin` sets `hooks` twice.",
                "reference": CHECK_REFERENCE + "wphx7006",
                "errors": [
                    {
                        "message": "WPHX7006: `WordPress.plugin` sets `hooks` twice. Fix: Remove one of the two `hooks` fields.",
                        "code": "WPHX7006",
                        "problem": "`WordPress.plugin` sets `hooks` twice.",
                        "fix": "Remove one of the two `hooks` fields.",
                        "reference": CHECK_REFERENCE + "wphx7006",
                        "source": first,
                    },
                    {
                        "message": "WPHX7011: `WordPress.plugin` sets `restNamespace` but declares no routes. Fix: Remove `restNamespace`.",
                        "code": "WPHX7011",
                        "problem": "`WordPress.plugin` sets `restNamespace` but declares no routes.",
                        "fix": "Remove `restNamespace`.",
                        "reference": CHECK_REFERENCE + "wphx7011",
                        "source": second,
                    },
                ],
            },
            extra_files={"src/pos/check/Twice.hx": TWICE_MACRO},
        )
        # Line 9 is "\t\tvar count = ;": Haxe stops at the semicolon, column 15.
        self.case(
            "a parse error",
            self.plugin,
            site,
            PARSE_ERROR,
            {"path": site, "origin": "project", "line": 9, "column": 15, "endLine": 9, "endColumn": 16},
            [f"{site}:9:15: wphx WPHX2002 [{STAGE}]: Expected expression", FIX],
        )
        # Line 9 is "\t\tChecks.check(42);": the call takes columns 3 to 18, and the
        # warning before the error points at 42 (columns 16 and 17). The warning
        # and the `... ` line that continues it are not errors.
        self.case(
            "a macro's warning of two lines, then its error",
            self.plugin,
            site,
            WARNING_THEN_ERROR,
            {"path": site, "origin": "project", "line": 9, "column": 3, "endLine": 9, "endColumn": 19},
            [f"{site}:9:3: wphx WPHX2002 [{STAGE}]: check refuses every value", FIX],
            expected_notes=None,
            extra_files={"src/pos/check/Checks.hx": CHECKS_MACRO},
        )
        # Line 10 is "\toverride public function get(key:String):Null<String> {":
        # get takes columns 27 to 29. Haxe 4.3.7's std/haxe/ds/StringMap.hx has
        # "\tfunction get(key:String):Null<T>;" on line 46: get takes columns 11
        # to 13. The note keeps that position: <haxe-std> in JSON, the absolute
        # path of the standard library on the terminal.
        own = {"path": site, "origin": "project", "line": 10, "column": 27, "endLine": 10, "endColumn": 30}
        self.case(
            "an override whose note is in the standard library",
            self.plugin,
            site,
            STD_OVERRIDE,
            own,
            [
                f"{site}:10:27: wphx WPHX2002 [{STAGE}]: Field get overrides parent class with different or incomplete type",
                re.compile(r"  \.\.\. (/\S+/std)/haxe/ds/StringMap\.hx:46:11: Base field is defined here"),
                "  ... error: Null<String> should be Null<Int>",
                "  ... have: (...) -> Null<...>",
                "  ... want: (...) -> Null<...>",
                FIX,
            ],
            expected_notes=[
                {
                    "message": "Base field is defined here",
                    "source": {
                        "path": "<haxe-std>/haxe/ds/StringMap.hx",
                        "origin": "external",
                        "line": 46,
                        "column": 11,
                        "endLine": 46,
                        "endColumn": 14,
                    },
                },
                {"message": "error: Null<String> should be Null<Int>", "source": own},
                {"message": "have: (...) -> Null<...>", "source": own},
                {"message": "want: (...) -> Null<...>", "source": own},
            ],
        )
        # Line 10 is "\t\tfinal count:Int = \"three\";", which only the private PHP
        # compile types (#if php): the declaration takes columns 3 to 28.
        self.case(
            "code that only the private PHP compile sees",
            self.plugin,
            site,
            PHP_ONLY_ERROR,
            {"path": site, "origin": "project", "line": 10, "column": 3, "endLine": 10, "endColumn": 29},
            [f"{site}:10:3: wphx WPHX5200 [private-php-emission]: String should be Int"] + PRIVATE_FIXES,
            code="WPHX5200",
            stage="private-php-emission",
        )
        # PositionProbe.hx line 6 is "\t\tfinal minutes:String = 25;": Haxe positions
        # the whole declaration with its semicolon, columns 3 to 28. The editor
        # compile types the modules that the block views reach, so the case also
        # imports the probe in RecipeEditor.hx, right after its package line.
        editor = "src/recipe/cards/editor/PositionProbe.hx"
        views = "src/recipe/cards/editor/RecipeEditor.hx"
        views_source = (self.example / views).read_text(encoding="utf-8")
        package_line = "package recipe.cards.editor;\n"
        assert views_source.startswith(package_line)
        self.case(
            "an error in the editor package (Genes)",
            self.example,
            editor,
            EDITOR_PROBE,
            {"path": editor, "origin": "project", "line": 6, "column": 3, "endLine": 6, "endColumn": 29},
            [f"{editor}:6:3: wphx WPHX2002 [{STAGE}]: Int should be String", FIX],
            extra_files={views: package_line + "\nimport recipe.cards.editor.PositionProbe;\n" + views_source[len(package_line):]},
        )
        # PositionProbe.hx line 6 is "\t\treturn dish.toUpperCase();": the call
        # takes columns 10 to 27.
        markup = "src/recipe/cards/markup/PositionProbe.hx"
        self.case(
            "code in the markup package that reflaxe.php refuses",
            self.example,
            markup,
            MARKUP_PROBE,
            {"path": markup, "origin": "project", "line": 6, "column": 10, "endLine": 6, "endColumn": 28},
            [
                f"{markup}:6:10: wphx WPHX2002 [{STAGE}]: reflaxe.php supports only source-owned static String calls in "
                "the admitted semantic slice",
                MARKUP_FIX,
            ],
        )


def main() -> None:
    executable = [sys.argv[1]] if len(sys.argv) > 1 else ["node", str(PACKAGE / "build/wphx.js")]
    check_parser()
    temporary_parent = Path(os.environ.get("TMPDIR", "/tmp")).resolve()
    with tempfile.TemporaryDirectory(prefix="wordpresshx-diagnostic-positions-", dir=temporary_parent) as directory:
        checks = Checks(executable, Path(directory).resolve())
        checks.run()
    if checks.failures:
        raise SystemExit("diagnostic position checks failed:\n" + "\n".join(checks.failures))
    print("diagnostic position checks passed")


if __name__ == "__main__":
    main()
