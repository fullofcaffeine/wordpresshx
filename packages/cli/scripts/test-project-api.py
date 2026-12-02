#!/usr/bin/env python3
"""Compile the Haxe project API against hook fixtures.

The positive fixture must produce the hand-written plan in
test/project-api/expected/hooks-plan.json. Each negative fixture must fail
with one positioned Haxe error: the expected line, the exact source text the
error range covers (or the line range of a multi-line entry), and the
expected message are written by hand below. The contract table that the wphx
plan reader uses must expand to the hand-written rows in CONTRACT_ROWS.

The generated adapter methods are checked at their own level: the CLI's
adapter generator, run on the Haxe interpreter, must print the hand-written
test/hook-adapter/expected/PrivateBridge.php.txt for a test-only action with
parameters and a filter, and that PHP must call the typed method on matching
arguments and report _doing_it_wrong only on mismatched ones.
"""

from __future__ import annotations

import json
import re
import subprocess
import sys
import tempfile
from pathlib import Path

PACKAGE = Path(__file__).resolve().parents[1]
REPOSITORY = PACKAGE.parents[1]
API = PACKAGE / "project-api"
FIXTURES = PACKAGE / "test/project-api"
ERROR = re.compile(
    r"^(?P<path>[^:]+\.hx):(?P<line>\d+): "
    r"(?:characters (?P<start>\d+)-(?P<end>\d+)|lines (?P<first>\d+)-(?P<last>\d+)) : (?P<message>.*)$"
)

# WordPress 7.0: do_action('init') passes nothing; apply_filters('the_title', $post_title, $post_id).
CONTRACT_ROWS = "init action () Void\nthe_title filter (String,Int) String\n"

TITLE_CONTRACT = "`the_title` (title:String, postId:Int)"
ONE_CALL = "Each WordPress.plugin hooks entry must be exactly one Hook.action or Hook.filter call"
CONSTANT_PRIORITY = (
    "Hook priority must be a compile-time constant: an Int literal, Priority.Earliest, "
    "Priority.Default, Priority.Late, or Priority.of(<Int literal>)"
)

# case: (line, source text under the error range or "lines A-B", message)
NEGATIVE_CASES: dict[str, tuple[int, str, str]] = {
    "FilterWrongReturn": (
        6,
        "titleLength",
        "Hook.filter callback negative.FilterWrongReturn.titleLength returns Int, but `the_title` filters a String value",
    ),
    "FilterVoidReturn": (
        6,
        "logTitle",
        "Hook.filter callback negative.FilterVoidReturn.logTitle must return the filtered String value of `the_title`",
    ),
    "NullableFilterReturn": (
        6,
        "maybeTitle",
        "Hook.filter callback negative.NullableFilterReturn.maybeTitle return must not be nullable in this profile",
    ),
    "FilterWithoutValue": (
        6,
        "fixedTitle",
        "Hook.filter callback negative.FilterWithoutValue.fixedTitle must accept the filtered value `title:String` as its first parameter",
    ),
    "ActionReturnsValue": (
        6,
        "boot",
        "Hook.action callback negative.ActionReturnsValue.boot must return Void: "
        "WordPress ignores the return value of an action callback",
    ),
    "TooManyArguments": (
        6,
        "decorate",
        "Hook.filter callback negative.TooManyArguments.decorate accepts 3 arguments, "
        f"but WordPress passes at most 2 arguments to {TITLE_CONTRACT}",
    ),
    "ActionWithArguments": (
        6,
        "boot",
        "Hook.action callback negative.ActionWithArguments.boot accepts 1 argument, "
        "but WordPress passes at most 0 arguments to `init` ()",
    ),
    "WrongArgumentType": (
        6,
        "decorate",
        "Hook.filter callback negative.WrongArgumentType.decorate parameter postId has type String, "
        "but `the_title` passes postId:Int at position 2",
    ),
    "OptionalArgument": (
        6,
        "decorate",
        "Hook.filter callback negative.OptionalArgument.decorate parameter postId must be required; "
        "WordPress passes an exact prefix of the hook arguments",
    ),
    "DuplicateRegistration": (
        9,
        "Hook.filter(Hooks.theTitle, decorate, Priority.of(20))",
        "Duplicate hook registration: negative.DuplicateRegistration.decorate is already registered on "
        "`the_title` at priority 20; WordPress keeps one entry per callback and priority",
    ),
    "SharedAdapterName": (
        9,
        "NegativeTitles.decorate",
        "Hook callbacks negative.SharedAdapterName.decorate and negative.NegativeTitles.decorate would share "
        "one PHP adapter method name; PHP method names are case-insensitive, so rename one of them",
    ),
    "AnonymousCallback": (
        6,
        "(title:String) -> title",
        "Hook.filter callback must be a named public static method: WordPress removes a callback by its "
        "exact identity, which an anonymous function does not have",
    ),
    "PrivateCallback": (
        6,
        "decorate",
        "Hook.filter callback must be a public static method on a primary project class",
    ),
    "RuntimePriority": (8, "late", CONSTANT_PRIORITY),
    "KindMismatch": (6, "Hooks.theTitle", "`the_title` is a filter; register it with Hook.filter"),
    "StringHookName": (
        6,
        '"the_title"',
        "Hook.filter requires a reviewed hook reference from wordpresshx.WordPress.Hooks, such as Hooks.theTitle",
    ),
    "OutsidePlugin": (
        7,
        "Hook.action(Hooks.init, boot)",
        "Hook.action must be listed in WordPress.plugin({hooks: [...]})",
    ),
    "EntryNotRegistration": (8, "registrations", ONE_CALL),
    "LambdaEntry": (6, "() -> Hook.filter(Hooks.theTitle, decorate)", ONE_CALL),
    "TernaryEntry": (6, "false ? Hook.filter(Hooks.theTitle, decorate) : null", ONE_CALL),
    "BlockEntry": (8, "lines 8-11", ONE_CALL),
    "WrappedEntry": (6, "NegativeTitles.action(Hook.filter(Hooks.theTitle, decorate))", ONE_CALL),
    "SuperglobalParameter": (
        6,
        "decorate",
        "Hook.filter callback negative.SuperglobalParameter.decorate parameter _GET has the name of a PHP "
        "superglobal, which PHP does not allow as a parameter; rename it",
    ),
    "OutsideSourceRoot": (
        6,
        "StringTools.trim",
        "Hook.filter callback StringTools.trim must be declared in a project source root (src)",
    ),
}


def compile_fixture(module: str, plan: Path) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        [
            "haxe",
            "-cp",
            str(API),
            "-cp",
            "src",
            module,
            "-D",
            "wordpress-hx-project-id=hook-tracer",
            "-D",
            "wordpress-hx-profile=wp70-release",
            "-D",
            "wordpress-hx-source-roots=src",
            "-D",
            f"wordpress-hx-plan-output={plan}",
            "--no-output",
        ],
        cwd=FIXTURES,
        text=True,
        capture_output=True,
        check=False,
    )


def check_positive(scratch: Path) -> None:
    plan = scratch / "hooks-plan.json"
    result = compile_fixture("fixture.hooks.Site", plan)
    if result.returncode != 0:
        raise SystemExit(f"positive hook fixture failed to compile:\n{result.stderr}")
    expected = json.loads((FIXTURES / "expected/hooks-plan.json").read_text(encoding="utf-8"))
    actual = json.loads(plan.read_text(encoding="utf-8"))
    if actual != expected:
        raise SystemExit(
            "positive hook plan differs from the hand-written expectation:\n"
            + json.dumps(actual, indent=2, sort_keys=True)
        )


def check_contract_table() -> None:
    result = subprocess.run(
        ["haxe", "-cp", str(API), "-cp", "src", "-main", "contracts.PrintContracts", "--interp"],
        cwd=FIXTURES,
        text=True,
        capture_output=True,
        check=False,
    )
    if result.returncode != 0 or result.stdout != CONTRACT_ROWS:
        raise SystemExit(f"reviewed hook contract table differs:\n{result.stdout}{result.stderr}")


ADAPTER_RUNNER = r"""<?php
declare(strict_types=1);

namespace Private\Probe {
    final class Site
    {
        /** @var list<string> */
        public static $calls = array();

        public static function onSave(int $postId, bool $update): void
        {
            self::$calls[] = 'onSave(' . $postId . ',' . ($update ? 'true' : 'false') . ')';
        }

        public static function shout(string $title): string
        {
            self::$calls[] = 'shout(' . $title . ')';
            return strtoupper($title);
        }
    }
}

namespace {
    $wrong = array();

    function _doing_it_wrong(string $function, string $message, string $version): void
    {
        global $wrong;
        $wrong[] = $function;
    }

    require $argv[1];
    $results = array(
        'actionMatch' => \Acme\Probe\PrivateBridge::onSave(7, true),
        'actionMismatch' => \Acme\Probe\PrivateBridge::onSave('7'),
        'filterMatch' => \Acme\Probe\PrivateBridge::shout('seed'),
        'filterMismatch' => \Acme\Probe\PrivateBridge::shout(null),
    );
    echo json_encode(array('calls' => \Private\Probe\Site::$calls, 'results' => $results, 'wrong' => $wrong)), "\n";
}
"""

# Hand-written: matching calls reach the typed methods and report nothing; each
# mismatched call reports once and never reaches its typed method.
ADAPTER_BEHAVIOR = {
    "calls": ["onSave(7,true)", "shout(seed)"],
    "results": {"actionMatch": None, "actionMismatch": None, "filterMatch": "SEED", "filterMismatch": None},
    "wrong": ["Acme\\Probe\\PrivateBridge::onSave", "Acme\\Probe\\PrivateBridge::shout"],
}


def check_adapter_shapes(scratch: Path) -> None:
    printed = subprocess.run(
        [
            "haxe",
            "-cp",
            str(PACKAGE / "src"),
            "-cp",
            str(REPOSITORY / "compiler/reflaxe.php/src"),
            "-cp",
            str(REPOSITORY / "compiler/wordpress/src"),
            "-cp",
            str(PACKAGE / "test/hook-adapter/src"),
            "-main",
            "hookadapter.PrintAdapters",
            "--interp",
        ],
        text=True,
        capture_output=True,
        check=False,
    )
    expected = (PACKAGE / "test/hook-adapter/expected/PrivateBridge.php.txt").read_text(encoding="utf-8")
    if printed.returncode != 0 or printed.stdout != expected:
        raise SystemExit(f"generated hook adapters differ from the hand-written PHP:\n{printed.stdout}{printed.stderr}")
    bridge = scratch / "PrivateBridge.php"
    bridge.write_text(printed.stdout, encoding="utf-8")
    runner = scratch / "run-adapters.php"
    runner.write_text(ADAPTER_RUNNER, encoding="utf-8")
    executed = subprocess.run(["php", str(runner), str(bridge)], text=True, capture_output=True, check=False)
    if executed.returncode != 0 or executed.stderr or json.loads(executed.stdout) != ADAPTER_BEHAVIOR:
        raise SystemExit(f"generated hook adapters behaved unexpectedly:\n{executed.stdout}{executed.stderr}")


def check_negative(scratch: Path, case: str, line: int, token: str, message: str) -> None:
    plan = scratch / f"{case}.json"
    result = compile_fixture(f"negative.{case}", plan)
    if result.returncode == 0:
        raise SystemExit(f"{case}: compiled, but a positioned error was expected")
    first = result.stderr.strip().splitlines()[0] if result.stderr.strip() else ""
    match = ERROR.match(first)
    if match is None:
        raise SystemExit(f"{case}: error has no Haxe source position:\n{result.stderr}")
    if match["path"] != f"src/negative/{case}.hx" or int(match["line"]) != line:
        raise SystemExit(f"{case}: error points at {match['path']}:{match['line']}, expected line {line}:\n{first}")
    if match["first"] is not None:
        covered = f"lines {match['first']}-{match['last']}"
    else:
        source_line = (FIXTURES / match["path"]).read_text(encoding="utf-8").splitlines()[line - 1]
        covered = source_line[int(match["start"]) - 1 : int(match["end"]) - 1]
    if covered != token:
        raise SystemExit(f"{case}: error range covers {covered!r}, expected {token!r}:\n{first}")
    if match["message"] != message:
        raise SystemExit(f"{case}: unexpected message:\n  actual:   {match['message']}\n  expected: {message}")


def main() -> None:
    version = subprocess.run(["haxe", "--version"], text=True, capture_output=True, check=True).stdout.strip()
    if version != "4.3.7":
        raise SystemExit(f"project API hook test requires Haxe 4.3.7, found {version}")
    fixtures = sorted(path.stem for path in (FIXTURES / "src/negative").glob("*.hx") if path.stem != "NegativeTitles")
    if fixtures != sorted(NEGATIVE_CASES):
        raise SystemExit(f"negative fixture files and expectations differ: {fixtures} vs {sorted(NEGATIVE_CASES)}")
    with tempfile.TemporaryDirectory(prefix="wordpresshx-project-api-") as raw:
        scratch = Path(raw)
        check_contract_table()
        check_adapter_shapes(scratch)
        check_positive(scratch)
        for case, (line, token, message) in NEGATIVE_CASES.items():
            check_negative(scratch, case, line, token, message)
    print(
        "WordPressHx project API hooks passed: contract table, adapter shapes, 1 positive plan, "
        f"{len(NEGATIVE_CASES)} positioned compile errors"
    )


if __name__ == "__main__":
    main()
    sys.exit(0)
