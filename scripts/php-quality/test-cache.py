#!/usr/bin/env python3
"""Check that the PHP quality gate's PHPStan cache never changes its verdict.

Run it after `bash scripts/php-quality/install.sh`:

    python3 scripts/php-quality/test-cache.py

CI runs it in the dev-php lane of the haxe job.

`wphx build` and `wphx dev` run tooling/php-quality/run.php with
`--cache=<project>/.wphx/runtime/php-quality`. Then PHPStan analyses a copy
of the plugin at a fixed place in that directory, with its temporary
directory there, so that its parsed WordPress stubs and compiled
configuration stay warm between runs. It still analyses every file and keeps
no result cache. This test builds a small plugin by hand: public files,
among them a function that the root file names in a string callable, and
below private/wordpresshx/ a class map and two classes. The public Report
calls the public Totals and the private Kitchen; the private Kitchen calls
the private Pantry. Then it changes one thing at a time and runs the gate,
with the cache and, for the verdicts, also without it. Each verdict is
written below by hand, and the run without a cache must give the same one:

1. the plugin passes with an empty cache; the cache then holds a copy of
   the plugin and PHPStan's caches, and a second run, which passes, adds
   nothing to PHPStan's caches of parsed files (PHPStan keys its compiled
   configuration by the whole environment, which a PHPStan that restarts
   itself without Xdebug changes on each run, so that one can be compiled
   again);
2. changes that make a file fail although it did not change itself, each
   then fixed: Totals::count() returns a string (Report::total() fails
   level 6); Kitchen::size() returns a string (the public Report::size()
   fails level 6); Pantry::shelves() is renamed (the private Kitchen fails
   level 0); the function that the root file names in a string is renamed
   (the root file fails level 6);
3. a damaged compiled PHPStan configuration in the cache: the plugin still
   passes; and a PHPStan cache that PHPStan cannot use (its tmpDir is a
   file): the run with the cache fails, the run without it passes, so the
   plugin passes, and the cache's PHPStan directory is replaced;
4. a cache left by another policy (a phpstan-<digest> directory of another
   name) is removed, and the plugin passes;
5. while another process holds the cache's lock, a run with a failing
   change waits 10 s, runs without the cache, fails, and leaves the cache's
   stage as it was; the run after the lock is released passes;
6. a cache directory whose path holds `%dir%`, which PHPStan's configuration
   would read as a parameter: the run uses no cache there and passes;
7. a cache whose stage cannot be replaced (its directory is read-only): the
   run uses no cache, passes, and writes nothing to standard error, which
   wphx would take for a failure;
8. PHPStan stops before it has a verdict, in a copy of the gate's folder:
   with a memory limit that is too small, and with a configuration that
   PHPStan refuses. run.php then exits 7 with WPHX3402, says so first, and
   names no file of the plugin.

A finding never comes with the list of files that PHPStan read.
"""

from __future__ import annotations

import fcntl
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
RUNNER = ROOT / "tooling/php-quality/run.php"

FILES = {
    "cache-check.php": """<?php
/**
 * Plugin Name: Cache Check
 */

declare(strict_types=1);

require_once __DIR__ . '/includes/autoload.php';
add_action( 'init', 'Cache\\Check\\boot' );
""",
    "includes/boot.php": """<?php

declare(strict_types=1);

namespace Cache\\Check;

function boot(): void {}
""",
    "includes/autoload.php": """<?php

declare(strict_types=1);

$class_map = require __DIR__ . '/../private/wordpresshx/classmap.php';
spl_autoload_register(
	static function ( string $class_name ) use ( $class_map ): void {
		if ( isset( $class_map[ $class_name ] ) ) {
			require_once $class_map[ $class_name ];
		}
	}
);
require_once __DIR__ . '/Totals.php';
require_once __DIR__ . '/Report.php';
return true;
""",
    "includes/Totals.php": """<?php

declare(strict_types=1);

namespace Cache\\Check;

final class Totals {
	public static function count(): int {
		return 3;
	}
}
""",
    "includes/Report.php": """<?php

declare(strict_types=1);

namespace Cache\\Check;

final class Report {
	public static function total(): int {
		return Totals::count();
	}

	public static function size(): int {
		return \\cache_check\\Kitchen::size();
	}
}
""",
    "private/wordpresshx/classmap.php": """<?php

declare(strict_types=1);

return array(
	'cache_check\\\\Kitchen' => __DIR__ . '/runtime/cache_check/Kitchen.php',
	'cache_check\\\\Pantry'  => __DIR__ . '/runtime/cache_check/Pantry.php',
);
""",
    "private/wordpresshx/runtime/cache_check/Kitchen.php": """<?php

namespace cache_check;

class Kitchen {
	public static function size(): int {
		return Pantry::shelves();
	}
}
""",
    "private/wordpresshx/runtime/cache_check/Pantry.php": """<?php

namespace cache_check;

class Pantry {
	public static function shelves(): int {
		return \\str_starts_with('shelves', 's') ? 4 : 0;
	}
}
""",
}

TOTALS = "includes/Totals.php"
KITCHEN = "private/wordpresshx/runtime/cache_check/Kitchen.php"
PANTRY = "private/wordpresshx/runtime/cache_check/Pantry.php"
COUNT_INT = "public static function count(): int {\n\t\treturn 3;"
COUNT_STRING = "public static function count(): string {\n\t\treturn 'three';"
SIZE_INT = "public static function size(): int {\n\t\treturn Pantry::shelves();"
SIZE_STRING = "public static function size(): string {\n\t\treturn (string) Pantry::shelves();"
PUBLIC_FAILURE = "PHPStan public level 6 failed"
PRIVATE_FAILURE = "PHPStan private level 0 failed"
TOTAL_ERROR = "Report::total() should return int but returns string"
SIZE_ERROR = "Report::size() should return int but returns string"
SHELVES_ERROR = "Call to an undefined static method cache_check\\Pantry::shelves()"
CALLABLE_ERROR = "add_action expects callable"
PASS = None


class Checks:
    def __init__(self, scratch: Path) -> None:
        self.stage = scratch / "stage"
        self.cache = scratch / "cache"
        self.temporary = scratch / "tmp"
        self.failures: list[str] = []
        for relative, text in FILES.items():
            path = self.stage / relative
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(text)
        self.cache.mkdir(mode=0o700)
        self.temporary.mkdir()

    def gate(self, cached: bool, cache: Path | None = None, runner: Path = RUNNER) -> subprocess.CompletedProcess[str]:
        command = ["php", str(runner), str(self.stage)] + ([f"--cache={cache or self.cache}"] if cached else [])
        # Each run gets the same TMPDIR, so the run without a cache keeps PHPStan's default tmpDir warm too.
        environment = {**os.environ, "TMPDIR": str(self.temporary)}
        return subprocess.run(command, cwd=ROOT, env=environment, text=True, capture_output=True, check=False, timeout=900)

    def edit(self, relative: str, old: str, new: str) -> None:
        path = self.stage / relative
        text = path.read_text()
        if old not in text:
            raise SystemExit(f"{relative} does not contain {old!r}")
        path.write_text(text.replace(old, new, 1))

    def verdict_problems(self, result: subprocess.CompletedProcess[str], expected: tuple[str, str] | None, label: str) -> list[str]:
        if expected is None:
            if result.returncode != 0 or "status=passed\n" not in result.stdout:
                return [f"{label}: expected a pass, got exit {result.returncode}: {result.stderr.strip()[:600]}"]
            return []
        check, message = expected
        if result.returncode != 6 or check not in result.stderr or message not in result.stderr:
            return [f"{label}: expected {check!r} with {message!r}, got exit {result.returncode}: {(result.stderr + result.stdout).strip()[:600]}"]
        if re.search(r"\.php \|", result.stderr):
            return [f"{label}: the message lists files without a finding: {result.stderr.strip()[:600]}"]
        return []

    def expect(self, name: str, expected: tuple[str, str] | None, compare: bool = True) -> subprocess.CompletedProcess[str]:
        cached = self.gate(True)
        problems = self.verdict_problems(cached, expected, "with the cache")
        if compare:
            problems += self.verdict_problems(self.gate(False), expected, "without a cache")
        self.check(name, problems)
        return cached

    def check(self, name: str, problems: list[str]) -> None:
        if problems:
            self.failures.append(name + ": " + "; ".join(problems))
            print(f"✗ {name}\n  " + "\n  ".join(problems), flush=True)
        else:
            print(f"✓ {name}", flush=True)

    def phpstan_caches(self) -> list[Path]:
        return sorted(path for path in self.cache.iterdir() if path.name.startswith("phpstan-") and path.is_dir())

    def containers(self) -> list[Path]:
        return sorted(self.cache.glob("phpstan-*/phpstan/cache/nette.configurator/Container_*.php"))

    def parsed_caches(self) -> list[Path]:
        return sorted(path for path in self.cache.glob("phpstan-*/phpstan/cache/PHPStan/**/*") if path.is_file())

    def run(self) -> None:
        self.expect("the plugin passes with an empty cache", PASS)
        problems = [] if len(self.phpstan_caches()) == 1 else [f"expected one PHPStan cache directory, found {self.phpstan_caches()}"]
        if not (self.cache / "stage/includes/Report.php").is_file():
            problems.append("the cache holds no copy of the plugin")
        parsed = self.parsed_caches()
        if not parsed or not self.containers():
            problems.append("PHPStan kept no parsed files or compiled configuration in the cache")
        result = self.gate(True)
        problems += self.verdict_problems(result, PASS, "the second run")
        if self.parsed_caches() != parsed:
            problems.append(f"the second run parsed files again: {sorted(set(self.parsed_caches()) - set(parsed))[:5]}")
        self.check("the cache keeps a copy of the plugin and PHPStan's caches, which the next run reuses", problems)

        for relative, old, new, failure, name in (
            (TOTALS, COUNT_INT, COUNT_STRING, (PUBLIC_FAILURE, TOTAL_ERROR), "a public change fails the unchanged public file that uses it"),
            (KITCHEN, SIZE_INT, SIZE_STRING, (PUBLIC_FAILURE, SIZE_ERROR), "a private change fails the unchanged public file that uses it"),
            (PANTRY, "str_starts_with(", "cache_check_unknown_prefix(", (PRIVATE_FAILURE, "Function cache_check_unknown_prefix not found"), "only the WordPress compatibility function resolves"),
            (PANTRY, "function shelves()", "function racks()", (PRIVATE_FAILURE, SHELVES_ERROR), "a private change fails the unchanged private file that uses it"),
            ("includes/boot.php", "function boot()", "function start()", (PUBLIC_FAILURE, CALLABLE_ERROR), "renaming a function that a string callable names fails the file that names it"),
        ):
            self.edit(relative, old, new)
            self.expect(name, failure)
            self.edit(relative, new, old)
            self.expect("fixed, the plugin passes again", PASS, compare=False)

        containers = self.containers()
        problems = [] if containers else ["the cache holds no compiled PHPStan configuration"]
        for container in containers:
            container.write_text("<?php this is not PHP (\n")
        problems += self.verdict_problems(self.gate(True), PASS, "with a damaged compiled configuration")
        self.check("a damaged compiled PHPStan configuration does not fail a passing plugin", problems)

        phpstan = self.phpstan_caches()[0] / "phpstan"
        shutil.rmtree(phpstan)
        phpstan.write_text("not a directory\n")
        problems = self.verdict_problems(self.gate(True), PASS, "with a PHPStan tmpDir that is a file")
        if not phpstan.is_dir():
            problems.append("the unusable PHPStan cache was not replaced")
        self.check("a PHPStan cache that PHPStan cannot use does not fail a passing plugin, and is replaced", problems)

        current = self.phpstan_caches()
        foreign = self.cache / "phpstan-0000000000000000"
        foreign.mkdir()
        (foreign / "left-over").write_text("another policy\n")
        problems = self.verdict_problems(self.gate(True), PASS, "with a cache of another policy beside it")
        if self.phpstan_caches() != current:
            problems.append(f"expected only {current}, found {self.phpstan_caches()}")
        self.check("a cache of another policy is removed, and the plugin passes", problems)

        stage_before = {path.relative_to(self.cache).as_posix(): path.read_bytes() for path in (self.cache / "stage").rglob("*") if path.is_file()}
        self.edit(KITCHEN, SIZE_INT, SIZE_STRING)
        with (self.cache / "lock").open("a") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
            started = time.monotonic()
            result = self.gate(True)
            waited = time.monotonic() - started
        problems = self.verdict_problems(result, (PUBLIC_FAILURE, SIZE_ERROR), "with the lock held elsewhere")
        if waited < 10:
            problems.append(f"the run did not wait for the lock ({waited:.1f} s)")
        stage_after = {path.relative_to(self.cache).as_posix(): path.read_bytes() for path in (self.cache / "stage").rglob("*") if path.is_file()}
        if stage_after != stage_before:
            problems.append("the run changed the cache's stage without its lock")
        self.check("while another process holds the lock, a run uses no cache and still fails", problems)
        self.edit(KITCHEN, SIZE_STRING, SIZE_INT)
        self.expect("after the lock is released, the fixed plugin passes with the cache", PASS, compare=False)

        odd = self.stage.parent / "odd %dir%" / "cache"
        odd.mkdir(parents=True, mode=0o700)
        problems = self.verdict_problems(self.gate(True, odd), PASS, "with a cache path that holds %dir%")
        if sorted(path.name for path in odd.iterdir()):
            problems.append(f"the run used that cache: {sorted(path.name for path in odd.iterdir())}")
        self.check("a cache path that PHPStan's configuration cannot hold is not used, and the plugin passes", problems)

        stage = self.cache / "stage" / "includes"
        stage.chmod(0o500)
        try:
            result = self.gate(True)
        finally:
            stage.chmod(0o700)
        problems = self.verdict_problems(result, PASS, "with a stage that cannot be replaced")
        if result.stderr.strip():
            problems.append(f"the run wrote to standard error: {result.stderr.strip()[:400]}")
        self.check("a cache that cannot be written is not used, and the run writes nothing to standard error", problems)

        self.expect_no_verdict(
            "PHPStan at its memory limit",
            "run.php",
            "const PHPSTAN_MEMORY_LIMIT = '768M';",
            "const PHPSTAN_MEMORY_LIMIT = '128M';",
            "WPHX3402 PHPStan public level 6 needed more than the 128M of memory that wphx allows it, so it stopped without a verdict. "
            "This is a limit of wphx, not a mistake in the project, and php.ini does not change it.\n",
        )
        self.expect_no_verdict(
            "a configuration that PHPStan refuses",
            "phpstan-private.neon",
            "    level: 0\n",
            "    level: 0\n    noSuchParameter: 1\n",
            "WPHX3402 PHPStan private level 0 stopped without a verdict (exit status 1). "
            "This is a fault of wphx, its installation or this machine, not a finding about the project. PHPStan wrote: Invalid configuration:",
        )

    def expect_no_verdict(self, name: str, changed: str, old: str, new: str, message: str) -> None:
        """Run the gate, with the cache and without it, from a copy of its folder in which one file is changed."""
        tools = Path(tempfile.mkdtemp(dir=self.stage.parent))
        for path in RUNNER.parent.iterdir():
            if path.is_file():
                shutil.copy(path, tools)
        (tools / "vendor").symlink_to(RUNNER.parent / "vendor")
        text = (tools / changed).read_text()
        if text.count(old) != 1:
            raise SystemExit(f"{changed} does not contain {old!r} exactly once")
        (tools / changed).write_text(text.replace(old, new))
        problems = []
        for label, cached in (("with the cache", True), ("without a cache", False)):
            result = self.gate(cached, runner=tools / "run.php")
            if result.returncode != 7 or not result.stderr.startswith(message) or "includes/" in result.stderr or "private/" in result.stderr:
                problems.append(f"{label}: expected exit 7 with {message!r}, got exit {result.returncode}: {result.stderr.strip()[:900]}")
        self.check(f"{name}: no verdict, said first, without a list of files", problems)


def main() -> None:
    if shutil.which("php") is None:
        raise SystemExit("the PHP quality cache check requires php on PATH")
    if not (ROOT / "tooling/php-quality/vendor/autoload.php").is_file():
        raise SystemExit("run bash scripts/php-quality/install.sh first")
    temporary_parent = Path(os.environ.get("TMPDIR", "/tmp")).resolve()
    with tempfile.TemporaryDirectory(prefix="wordpresshx-quality-cache-test-", dir=temporary_parent) as directory:
        checks = Checks(Path(directory).resolve())
        checks.run()
    if checks.failures:
        raise SystemExit("PHP quality cache checks failed:\n" + "\n".join(checks.failures))
    print("PHP quality cache checks passed")


if __name__ == "__main__":
    main()
