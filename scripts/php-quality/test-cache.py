#!/usr/bin/env python3
"""Check that the PHP quality gate's cache never changes its verdict.

Run it after `bash scripts/php-quality/install.sh`:

    python3 scripts/php-quality/test-cache.py

scripts/php-quality/test-production.sh runs it in CI.

`wphx build` and `wphx dev` run tooling/php-quality/run.php with
`--cache=<project>/.wphx/runtime/php-quality`. The run copies the plugin to a
fixed stage in that directory and gives PHPStan a fixed tmpDir there, so
PHPStan's result cache serves the next run: PHPStan analyses again only the
changed files and the files that depend on them. A verdict must not depend
on what the cache holds. This test builds a small plugin by hand: four
public files and, below private/wordpresshx/, a class map and two classes.
The public Report calls the public Totals and the private Kitchen; the
private Kitchen calls the private Pantry. Then it changes one file at a time
and runs the gate after each change twice, with the cache and without it.
Each verdict is written below by hand, and the run without a cache must give
the same one:

1. the plugin passes (an empty cache), and passes again (a full cache);
2. Totals::count() returns a string: Report::total(), whose file did not
   change, fails PHPStan level 6 (PHPStan's own record of which file uses
   which);
3. Totals is fixed: the error is gone, also though the cache held it;
4. Kitchen::size() returns a string: the public Report::size() fails level 6.
   PHPStan does not follow a public file's use of a private class, which the
   public analysis does not analyse; run.php names the private files' digest
   in the autoload file, whose hash PHPStan's cache records;
5. Kitchen is fixed: the plugin passes;
6. Pantry::shelves() is renamed: the private Kitchen fails level 0;
7. Pantry is fixed: the plugin passes;
8. a cache whose result files hold bytes that are not PHP, with Report
   failing: the run fails, and the next passing state passes;
9. a cache left by another policy (a phpstan-<digest> directory of another
   name) is removed, and the plugin passes;
10. while another process holds the cache's lock, a run with a failing
    change waits 10 s, runs without the cache, fails, and leaves the cache's
    stage as it was; the run after the lock is released passes.
"""

from __future__ import annotations

import fcntl
import os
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
		return 4;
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

    def gate(self, cached: bool) -> subprocess.CompletedProcess[str]:
        command = ["php", str(RUNNER), str(self.stage)] + ([f"--cache={self.cache}"] if cached else [])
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

    def run(self) -> None:
        self.expect("the plugin passes with an empty cache", PASS)
        caches = self.phpstan_caches()
        problems = [] if len(caches) == 1 else [f"expected one PHPStan cache directory, found {caches}"]
        for name in ("result-public.php", "result-private.php"):
            if caches and not (caches[0] / name).is_file():
                problems.append(f"PHPStan kept no {name}")
        if not (self.cache / "stage/includes/Report.php").is_file():
            problems.append("the cache holds no copy of the plugin")
        self.check("the run keeps PHPStan's result caches and a copy of the plugin in the cache", problems)
        self.expect("the plugin passes again with a full cache", PASS)

        self.edit(TOTALS, COUNT_INT, COUNT_STRING)
        self.expect("a public change fails the unchanged public file that uses it", (PUBLIC_FAILURE, TOTAL_ERROR))
        self.edit(TOTALS, COUNT_STRING, COUNT_INT)
        self.expect("fixing the public change makes the error go away", PASS)

        self.edit(KITCHEN, SIZE_INT, SIZE_STRING)
        self.expect("a private change fails the unchanged public file that uses it", (PUBLIC_FAILURE, SIZE_ERROR))
        self.edit(KITCHEN, SIZE_STRING, SIZE_INT)
        self.expect("fixing the private change makes the error go away", PASS)

        self.edit(PANTRY, "function shelves()", "function racks()")
        self.expect("a private change fails the unchanged private file that uses it", (PRIVATE_FAILURE, SHELVES_ERROR))
        self.edit(PANTRY, "function racks()", "function shelves()")
        self.expect("fixing that private change makes the error go away", PASS)

        for result in self.phpstan_caches()[0].glob("result-*.php"):
            result.write_text("not a PHPStan result cache\n")
        self.edit(TOTALS, COUNT_INT, COUNT_STRING)
        self.expect("result caches that are not PHP do not hide an error", (PUBLIC_FAILURE, TOTAL_ERROR), compare=False)
        self.edit(TOTALS, COUNT_STRING, COUNT_INT)
        self.expect("after them, the fixed plugin passes", PASS, compare=False)

        current = self.phpstan_caches()
        foreign = self.cache / "phpstan-0000000000000000"
        foreign.mkdir()
        (foreign / "result-public.php").write_text("<?php return array();\n")
        self.expect("with a cache of another policy beside it, the plugin passes", PASS, compare=False)
        problems = [] if self.phpstan_caches() == current else [f"expected only {current}, found {self.phpstan_caches()}"]
        self.check("the cache of another policy is removed", problems)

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
