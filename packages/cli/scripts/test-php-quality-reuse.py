#!/usr/bin/env python3
"""Check when `wphx build` reuses the last passing PHP quality result.

Run it after `npm --prefix packages/cli run build`:

    python3 packages/cli/scripts/test-php-quality-reuse.py [<wphx executable>]

The default executable is packages/cli/build/wphx.js, run with node. CI runs
this script in the cli lane of the haxe job, after the README quick start,
with the wphx that the quick start builds.

After a build publishes, wphx stores the passing PHP quality receipt in
.wphx/runtime/php-quality-reuse.json with a key: the staged files, the custom
capabilities, the policy and Composer lock digests, the installed Composer tools, what the `php` on the
PATH reports about itself, and the running wphx's JavaScript. A later build
with the same key reuses the receipt and says so; anything else runs the PHP
tools. Each case runs `wphx build` in one plugin that `wphx new plugin`
creates and reads which of the two happened from the line wphx prints for the
format-and-static-check stage. The expected line and reason are written here
by hand from PluginProjectBuild.hx.

Each case changes one input against a record that the build before it would
reuse, then puts that record back, so the case's result comes from that one
input:

- the first build runs the tools and stores the record; the second reuses it;
- one changed byte in an emitted PHP file runs the tools;
- a different PHP configuration (an extra ini file) runs the tools;
- a wphx whose JavaScript differs by one appended comment runs the tools;
- a tool bundle whose vendor/composer/installed.json differs runs the tools;
- a record stored under another policy digest runs the tools (the real policy
  is embedded in wphx, so a real policy change is also a wphx change);
- a record stored for other custom capabilities (Capability.custom), but the
  same PHP, runs the tools;
- a record whose key matches but whose receipt contradicts the emission, and
  a corrupt record, run the tools and are replaced;
- a failing gate run leaves the stored record as it was. It uses a `php`
  first on PATH that fails only for the gate's run.php.

A build that runs the PHP tools also keeps PHPStan's cache in
.wphx/runtime/php-quality: a copy of the checked plugin and a
phpstan-<policy> directory with PHPStan's compiled configuration. When that
directory is deleted, the next build that runs the tools makes it again.
(scripts/php-quality/test-cache.py checks that the cache never changes a
verdict.)
"""

from __future__ import annotations

import json
import os
import re
import shlex
import shutil
import stat
import subprocess
import sys
import tempfile
from pathlib import Path

PACKAGE = Path(__file__).resolve().parents[1]
SLUG = "reuse-check"
RECORD = Path(".wphx/runtime/php-quality-reuse.json")
CACHE = Path(".wphx/runtime/php-quality")
RAN_LINE = "✓ format-and-static-check"
REUSED_REASON = "reused the last passing PHP quality result (same generated PHP, policy, tools, PHP and wphx)"
REUSED_LINE = f"{RAN_LINE}: {REUSED_REASON}"
KEY_FIELDS = [
    "composerLockSha256",
    "customCapabilities",
    "installedToolsSha256",
    "phpRuntimeSha256",
    "policySha256",
    "stageSha256",
    "wphxSha256",
]


def canonical(value: object) -> bytes:
    return (json.dumps(value, sort_keys=True, separators=(",", ":"), ensure_ascii=False) + "\n").encode()


def tree(root: Path) -> dict[str, bytes]:
    return {path.relative_to(root).as_posix(): path.read_bytes() for path in sorted(root.rglob("*")) if path.is_file()}


class Checks:
    def __init__(self, executable: list[str], scratch: Path) -> None:
        self.executable = executable
        self.scratch = scratch
        self.failures: list[str] = []
        created = subprocess.run(
            executable + ["new", "plugin", SLUG, "--project", str(scratch)],
            text=True,
            capture_output=True,
            check=False,
        )
        if created.returncode != 0:
            raise SystemExit("wphx new plugin failed:\n" + created.stdout + created.stderr)
        self.project = scratch / SLUG
        self.record = self.project / RECORD
        self.site = self.project / "src/reuse/check/Site.hx"
        self.root_php = self.project / "build/wordpress" / SLUG / f"{SLUG}.php"
        # The compiled wphx: the directory of its entry file, with the
        # php-quality and browser-sdk links beside it.
        self.runtime = Path(executable[-1]).resolve().parent

    def build(
        self,
        json_mode: bool = False,
        executable: list[str] | None = None,
        environment: dict[str, str] | None = None,
    ) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            (executable or self.executable) + ["build"] + (["--json"] if json_mode else []),
            cwd=self.project,
            env={**os.environ, **(environment or {})},
            text=True,
            capture_output=True,
            check=False,
            timeout=600,
        )

    def check(self, name: str, problems: list[str]) -> None:
        if problems:
            self.failures.append(name + ": " + "; ".join(problems))
            print(f"✗ {name}")
        else:
            print(f"✓ {name}")

    def expect_build(
        self,
        name: str,
        line: str,
        executable: list[str] | None = None,
        environment: dict[str, str] | None = None,
    ) -> None:
        result = self.build(executable=executable, environment=environment)
        problems = []
        if result.returncode != 0:
            problems.append(f"wphx build exited {result.returncode}: {result.stderr.strip()}")
        stage_lines = [value for value in result.stdout.splitlines() if value.startswith(RAN_LINE)]
        if stage_lines != [line]:
            problems.append(f"format-and-static-check printed {stage_lines!r}, expected {[line]!r}")
        self.check(name, problems)

    def load_record(self) -> dict:
        return json.loads(self.record.read_bytes())

    def write_record(self, record: dict) -> None:
        self.record.write_bytes(canonical(record))

    def record_problems(self) -> list[str]:
        if not self.record.is_file():
            return ["no reuse record was stored"]
        data = self.record.read_bytes()
        record = json.loads(data)
        problems = []
        if canonical(record) != data:
            problems.append("the reuse record is not canonical JSON")
        if sorted(record) != ["key", "receipt", "schema"] or record["schema"] != "wordpress-hx.php-quality-reuse.v1":
            problems.append(f"unexpected reuse record fields {sorted(record)!r}")
        elif sorted(record["key"]) != KEY_FIELDS:
            problems.append(f"unexpected key fields {sorted(record['key'])!r}")
        elif "status=passed\n" not in record["receipt"]:
            problems.append("the stored receipt is not a passing one")
        mode = stat.S_IMODE(self.record.stat().st_mode)
        if mode != 0o600:
            problems.append(f"the reuse record has mode {mode:o}, expected 600")
        return problems

    def cache_problems(self) -> list[str]:
        cache = self.project / CACHE
        problems = []
        if not (cache / "stage" / f"{SLUG}.php").is_file():
            problems.append("the PHP quality cache holds no copy of the plugin")
        phpstan = [path for path in cache.glob("phpstan-*") if path.is_dir()]
        if len(phpstan) != 1 or not list(phpstan[0].glob("phpstan/cache/nette.configurator/Container_*.php")):
            problems.append(f"expected one PHPStan cache with a compiled configuration, found {phpstan}")
        return problems

    def set_version(self, version: str) -> None:
        source = self.site.read_text()
        start = source.index("WordPress.plugin(")
        end = source.index(");", start) + 2
        self.site.write_text(source[:start] + f'WordPress.plugin({{version: "{version}"}});' + source[end:])

    def runtime_copy(self, name: str) -> Path:
        """A copy of the compiled wphx whose links still point at the real bundles."""
        copy = self.scratch / name
        shutil.copytree(self.runtime, copy, symlinks=True)
        return copy

    def run(self) -> None:
        self.expect_build("first build runs the PHP tools and stores the result", RAN_LINE)
        self.check("the stored record holds the key and a passing receipt", self.record_problems())
        self.check("the build keeps PHPStan's cache in .wphx/runtime/php-quality", self.cache_problems())
        outputs = tree(self.project / "build")
        record = self.record.read_bytes()

        self.expect_build("second build reuses the result", REUSED_LINE)
        problems = []
        if tree(self.project / "build") != outputs:
            problems.append("the reused build changed build/")
        if self.record.read_bytes() != record:
            problems.append("a reused build rewrote the record")
        self.check("a reused build publishes the same bytes", problems)

        result = self.build(json_mode=True)
        events = [json.loads(line) for line in result.stdout.splitlines() if line.startswith("{")]
        quality = [
            event
            for event in events
            if event.get("event") == "stage-completed" and event.get("stage") == "format-and-static-check"
        ]
        problems = []
        if result.returncode != 0:
            problems.append(f"wphx build --json exited {result.returncode}")
        if len(quality) != 1 or quality[0]["payload"].get("reason") != REUSED_REASON:
            problems.append(f"format-and-static-check events {quality!r}")
        self.check("JSON output names the reuse in the stage reason", problems)

        # The plugin header's version: 0.0.0 becomes 0.0.1, one byte of the root PHP file.
        before = self.root_php.read_bytes()
        stage_before = self.load_record()["key"]["stageSha256"]
        shutil.rmtree(self.project / CACHE)
        self.set_version("0.0.1")
        self.expect_build("one changed byte in emitted PHP runs the PHP tools", RAN_LINE)
        self.check("after the cache directory was deleted, the build makes it again", self.cache_problems())
        after = self.root_php.read_bytes()
        problems = []
        if len(before) != len(after) or sum(1 for a, b in zip(before, after) if a != b) != 1:
            problems.append("the emitted root PHP file did not change by exactly one byte")
        if self.load_record()["key"]["stageSha256"] == stage_before:
            problems.append("the stored stage digest did not change")
        self.check("the record now names the changed stage", problems + self.record_problems())
        self.expect_build("the next build reuses the new result", REUSED_LINE)
        reusable = self.record.read_bytes()

        # PHP_INI_SCAN_DIR with an empty first entry keeps PHP's own scan
        # directory and adds one more ini file, which holds only a comment.
        ini_root = self.scratch / "extra-ini"
        ini_root.mkdir()
        (ini_root / "zz-wordpresshx-reuse-check.ini").write_text("; added by test-php-quality-reuse.py\n")
        self.expect_build(
            "a different PHP configuration runs the PHP tools",
            RAN_LINE,
            environment={"PHP_INI_SCAN_DIR": os.pathsep + str(ini_root)},
        )
        self.record.write_bytes(reusable)

        changed_wphx = self.runtime_copy("changed-wphx")
        with (changed_wphx / "wphx.js").open("a") as entry:
            entry.write("// appended by test-php-quality-reuse.py\n")
        self.expect_build(
            "a wphx with different JavaScript runs the PHP tools",
            RAN_LINE,
            executable=["node", str(changed_wphx / "wphx.js")],
        )
        self.record.write_bytes(reusable)

        changed_tools = self.runtime_copy("changed-tools")
        bundle = changed_tools / "php-quality"
        real_bundle = bundle.resolve(strict=True)
        bundle.unlink()
        shutil.copytree(real_bundle, bundle, symlinks=True, ignore=shutil.ignore_patterns(".cache"))
        with (bundle / "vendor/composer/installed.json").open("a") as installed:
            installed.write("\n")
        self.expect_build(
            "a tool bundle with a different installed.json runs the PHP tools",
            RAN_LINE,
            executable=["node", str(changed_tools / "wphx.js")],
        )
        self.record.write_bytes(reusable)
        self.expect_build("the restored record is reused again", REUSED_LINE)

        record = self.load_record()
        policy = record["key"]["policySha256"]
        record["key"]["policySha256"] = ("0" if policy[0] != "0" else "1") + policy[1:]
        self.write_record(record)
        self.expect_build("a record of another policy digest runs the PHP tools", RAN_LINE)
        self.check(
            "the record names the current policy again",
            [] if self.load_record()["key"]["policySha256"] == policy else ["the stored policy digest was not replaced"],
        )

        record = self.load_record()
        record["key"]["customCapabilities"] = "manage_board"
        self.write_record(record)
        self.expect_build("a record of other custom capabilities runs the PHP tools", RAN_LINE)
        self.check(
            "the record holds the plugin's custom capabilities again",
            [] if self.load_record()["key"]["customCapabilities"] == "" else ["the stored custom capabilities were not replaced"],
        )

        record = self.load_record()
        count = re.search(r"^phpFileCount=(\d+)$", record["receipt"], re.MULTILINE)
        if count is None:
            raise SystemExit("the stored receipt has no phpFileCount line")
        record["receipt"] = record["receipt"].replace(count.group(0), f"phpFileCount={int(count.group(1)) + 1}")
        self.write_record(record)
        self.expect_build("a receipt that contradicts the emission runs the PHP tools", RAN_LINE)
        self.check("the contradicting receipt is replaced", self.record_problems())

        self.record.write_bytes(b"{not json\n")
        self.expect_build("a corrupt record runs the PHP tools", RAN_LINE)
        self.check("the corrupt record is replaced", self.record_problems())

        # A failing run stores nothing: a php wrapper fails the gate's run.php.
        stored = self.record.read_bytes()
        self.set_version("0.0.2")
        real_php = shutil.which("php")
        if real_php is None:
            raise SystemExit("the PHP quality reuse check requires php on PATH")
        wrapper_root = self.scratch / "failing-php"
        wrapper_root.mkdir()
        wrapper = wrapper_root / "php"
        wrapper.write_text(
            "#!/bin/sh\n"
            'case "$1" in\n'
            '  */run.php) echo "deliberate PHP quality failure" >&2; exit 1 ;;\n'
            "esac\n"
            f'exec {shlex.quote(real_php)} "$@"\n'
        )
        wrapper.chmod(0o755)
        failed = self.build(environment={"PATH": str(wrapper_root) + os.pathsep + os.environ.get("PATH", "")})
        problems = []
        if failed.returncode != 5:
            problems.append(f"wphx build exited {failed.returncode}, expected 5")
        if not failed.stderr.startswith("wphx WPHX3400 [format-and-static-check]: ") or "deliberate PHP quality failure" not in failed.stderr:
            problems.append(f"unexpected diagnostic: {failed.stderr.strip()!r}")
        if self.record.read_bytes() != stored:
            problems.append("a failing run changed the stored record")
        self.check("a failing run leaves the stored record as it was", problems)
        self.expect_build("the build after a failing run runs the PHP tools", RAN_LINE)


def main() -> None:
    executable = [sys.argv[1]] if len(sys.argv) > 1 else ["node", str(PACKAGE / "build/wphx.js")]
    temporary_parent = Path(os.environ.get("TMPDIR", "/tmp")).resolve()
    with tempfile.TemporaryDirectory(prefix="wordpresshx-php-quality-reuse-", dir=temporary_parent) as directory:
        checks = Checks(executable, Path(directory).resolve())
        checks.run()
    if checks.failures:
        raise SystemExit("PHP quality reuse checks failed:\n" + "\n".join(checks.failures))
    print("PHP quality reuse checks passed")


if __name__ == "__main__":
    main()
