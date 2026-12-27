#!/usr/bin/env python3
"""Check `externPhp`: PHP files of another plugin that declare the functions and classes that Haxe externs name.

Run it after `npm --prefix packages/cli run build`:

    python3 packages/cli/scripts/test-extern-php.py [<wphx executable>]

The default executable is packages/cli/build/wphx.js, run with node. CI runs
it in the dev-php lane of the haxe job.

A plugin of `wphx new plugin` calls a function and creates an object of a
class that a PHP file beside the project declares. PHPStan checks the names in
the generated PHP. The expected outcomes, written by hand:

1. without `externPhp`, `wphx build` fails with WPHX3404, which names the Haxe
   class, the function, the class and the option, and publishes nothing. An AI
   agent that runs `wphx build` gets the same message as a person;
2. with it, the build passes, and no published file holds the other plugin's
   PHP or its path;
3. a function or a static method that goes from the other plugin's file fails
   the next build, although the generated PHP, and so the stored result, is
   the same; a misspelt WordPress function still fails too;
4. a PHP file with a syntax error fails with WPHX3400, which names the file
   and the reason, whatever php.ini says about errors;
5. `wphx dev` checks again when the PHP file alone is saved: removing the
   function gives a WPHX3404 warning, and putting it back ends the warning;
   and a save made while the project could not be read is not lost.
"""

from __future__ import annotations

import os
import subprocess
import sys
import tempfile
from importlib import import_module
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
quality = import_module("test-dev-php-quality")
warm = quality.warm

OTHER = "../old-shop/old-shop.php"
OTHER_PHP = """<?php
// Plugin Name: Old Shop
if ( ! defined( 'ABSPATH' ) ) {
	exit;
}
require_once __DIR__ . '/not-there.php';

/** The price of a product in cents, or null. */
function old_shop_price( string $product ): ?int {
	return 'bread' === $product ? 250 : null;
}

final class Old_Shop_Basket {
	public function total(): int {
		return 0;
	}

	public static function currency(): string {
		return 'EUR';
	}
}

// PHP 8.1: the other plugin may need a newer PHP than the generated plugin does.
enum Old_Shop_Size: string {
	case Small = 's';
}
"""
SITE = """package quality.check;

import wordpresshx.WordPress;

final class Site {
	public static final definition = WordPress.plugin({
		hooks: [Hook.filter(Hooks.theTitle, Prices.title)]
	});
}
"""
PRICES = """package quality.check;

@:phpGlobal private extern class OldShop {
	static function old_shop_price(product:String):Null<Int>;
}

@:native("Old_Shop_Basket") private extern class Basket {
	function new();
	function total():Int;
	static function currency():String;
}

final class Prices {
	public static function title(title:String):String {
		final cents = OldShop.old_shop_price(title);
		return cents == null ? title : title + " " + (cents + new Basket().total()) + Basket.currency();
	}
}
"""
REUSED = "reused the last passing PHP quality result"
# PHPStan writes more when it finds one of these, which mark an AI agent. The test runs as a person does, whoever starts it.
AGENT_VARIABLES = (
    "AI_AGENT", "AMP_CURRENT_THREAD_ID", "AUGMENT_AGENT", "CLAUDECODE", "CLAUDE_CODE", "CODEX_SANDBOX", "CODEX_THREAD_ID",
    "CURSOR_AGENT", "CURSOR_TRACE_ID", "GEMINI_CLI", "OPENCODE", "OPENCODE_CLIENT", "REPL_ID",
)
OPTION = SITE.replace("WordPress.plugin({\n", 'WordPress.plugin({\n\t\texternPhp: ["' + OTHER + '"],\n')


def main() -> None:
    # wphx runs in the test's projects, so a path relative to the current directory is made absolute.
    argument = sys.argv[1] if len(sys.argv) > 1 else None
    executable = ["node", str(quality.PACKAGE / "build/wphx.js")] if argument is None else [str(Path(argument).resolve()) if os.sep in argument else argument]
    failures: list[str] = []
    for variable in AGENT_VARIABLES:
        os.environ.pop(variable, None)

    def check(name: str, problems: list[str]) -> None:
        if problems:
            failures.append(name + ": " + "; ".join(problems))
            print(f"✗ {name}\n  " + "\n  ".join(problems), flush=True)
        else:
            print(f"✓ {name}", flush=True)

    with tempfile.TemporaryDirectory(prefix="wordpresshx-extern-php-", dir=Path(os.environ.get("TMPDIR", "/tmp")).resolve()) as directory:
        scratch = Path(directory).resolve()
        project = quality.make_project(executable, scratch, dict(os.environ))
        (project / quality.SOURCE / "Kitchen.hx").unlink()
        site = project / quality.SOURCE / "Site.hx"
        prices = project / quality.SOURCE / "Prices.hx"
        other = (project / OTHER).resolve()
        other.parent.mkdir()
        site.write_text(SITE)
        prices.write_text(PRICES)
        other.write_text(OTHER_PHP)

        def fails(name: str, code: str, parts: list[str], variables: dict[str, str] | None = None) -> None:
            done = subprocess.run(executable + ["build"], cwd=project, env={**os.environ, **(variables or {})}, text=True, capture_output=True, check=False, timeout=600)
            output = done.stdout + done.stderr
            problems = [] if done.returncode == 5 else [f"exit {done.returncode}, not 5"]
            problems += [f"the output does not say {part!r}" for part in [f"wphx {code} ", *parts] if part not in output]
            check(name, problems + ([output] if problems else []))

        def published() -> dict[str, bytes]:
            output = project / quality.OUTPUT
            return {path.relative_to(output).as_posix(): path.read_bytes() for path in output.rglob("*") if path.is_file()}

        for reader, variables in (("", {}), (", also for an AI agent", {"AI_AGENT": "1"})):
            fails(
                "without externPhp, the build names the Haxe class, the PHP function and class, and the option" + reader,
                "WPHX3404",
                ["quality/check/Prices.php: Function old_shop_price not found", "Old_Shop_Basket", 'externPhp: ["../old-shop/old-shop.php"]'],
                variables,
            )
        check("and publishes nothing", [f"{name} was published" for name in published()])

        site.write_text(OPTION)
        done = subprocess.run(executable + ["build"], cwd=project, text=True, capture_output=True, check=False, timeout=600)
        problems = [] if done.returncode == 0 else [f"exit {done.returncode}: {done.stdout}{done.stderr}"]
        files = published()
        problems += [] if any(name.endswith(".php") for name in files) else ["no PHP was published"]
        problems += [f"{name} holds {text!r}" for name, content in files.items() for text in ("not-there.php", "old-shop/old-shop.php") if text.encode() in content]
        check("with externPhp, the build passes and publishes nothing of the other plugin", problems)

        other.write_text(OTHER_PHP.replace("function old_shop_price", "function old_shop_cost"))
        fails(
            "a function that goes from the other plugin fails the next build",
            "WPHX3404",
            ["Function old_shop_price not found", f"nor in the files of `externPhp` ({OTHER})"],
        )
        other.write_text(OTHER_PHP.replace("function currency", "function money"))
        fails("so does a static method that goes from its class", "WPHX3404", ["undefined static method Old_Shop_Basket::currency()"])
        other.write_text(OTHER_PHP)
        prices.write_text(PRICES.replace("old_shop_price", "delete_transiet"))
        fails("a misspelt WordPress function fails too", "WPHX3404", ["Function delete_transiet not found"])
        prices.write_text(PRICES)
        other.write_text(OTHER_PHP + "function (\n")
        for ini in ("", "display_errors=0\nlog_errors=1\n"):
            (scratch / "ini").mkdir(exist_ok=True)
            (scratch / "ini/errors.ini").write_text(ini)
            fails(
                "a syntax error in the other plugin's file names that file and the reason" + (", also when PHP displays no errors" if ini else ""),
                "WPHX3400",
                [f"php -l found an error in {OTHER}, which `externPhp` names", "Unclosed '('"],
                {"PHP_INI_SCAN_DIR": f":{scratch / 'ini'}"},
            )
        other.write_text(OTHER_PHP)
        check("the failed builds left the published plugin as it was", [] if published() == files else ["the published files changed"])

        # The build's stored result would answer the first check of wphx dev.
        (project / quality.RECEIPT).unlink()
        session = warm.Session(executable, project, dict(os.environ))
        codes = ("WPHX3400", "WPHX3401", "WPHX3404")
        try:
            ready = session.wait_for(lambda value: value.get("event") == "watch-ready", 0)
            first = quality.gate_verdict(session, ready, codes)
            check("wphx dev: the plugin passes the check", [] if first.get("code") == "WPHX3401" else [f"got {first}"])
            before = len(session.events)
            warm.save(other, OTHER_PHP.replace("function old_shop_price", "function old_shop_cost").encode())
            verdict = quality.gate_verdict(session, before, codes)
            problems = [] if verdict.get("code") == "WPHX3404" else [f"expected WPHX3404, got {verdict}"]
            if "externPhp" not in " ".join(str(item) for item in verdict.get("remediations", [])):
                problems.append("the warning does not name the option externPhp")
            check("wphx dev checks again when the function goes from the other plugin's file", problems)

            before = len(session.events)
            warm.save(other, OTHER_PHP.encode())
            outcome = session.settle(before)
            # The PHP is that of the first check, whose passing result wphx stored.
            reused = [value for value in session.events[before : outcome + 1] if REUSED in str(quality.payload(value).get("reason"))]
            problems = [] if reused else ["the build did not reuse the first passing result"]
            if quality.diagnostics(session, "WPHX3404", before):
                problems.append("the warning came again")
            check("wphx dev: the warning ends when the function is back", problems)

            # The save comes while the project cannot be read, so the build that it asks for is not made.
            configuration = project / "wordpress-hx.json"
            text = configuration.read_bytes()
            before = len(session.events)
            warm.save(configuration, b"{")
            broken = session.wait_for(lambda value: value.get("event") == "build-retained", before)
            warm.save(other, OTHER_PHP.replace("function old_shop_price", "function old_shop_cost").encode())
            session.wait_for(lambda value: value.get("event") == "build-retained", broken + 1)
            before = len(session.events)
            warm.save(configuration, text)
            verdict = quality.gate_verdict(session, before, codes)
            check("wphx dev checks a file that was saved while wordpress-hx.json was broken", [] if verdict.get("code") == "WPHX3404" else [f"got {verdict}"])
        finally:
            status = session.stop()
            check("Ctrl-C stops wphx dev", [] if status == 130 else [f"wphx dev exited {status}"])
    if failures:
        raise SystemExit("externPhp checks failed:\n" + "\n".join(failures))
    print("externPhp checks passed")


if __name__ == "__main__":
    main()
