#!/usr/bin/env python3
"""Check when `wphx build` reuses the last passing PHP quality result.

Run it after `npm --prefix packages/cli run build`:

    python3 packages/cli/scripts/test-php-quality-reuse.py [<wphx executable>]

The default executable is packages/cli/build/wphx.js, run with node.
`scripts/examples/test-quick-start.sh` runs this script with the wphx it
builds and links.

After a build publishes, wphx stores the passing PHP quality receipt in
.wphx/runtime/php-quality-reuse.json with a key: the staged files, the policy
and Composer lock digests, the installed Composer tools, `php --version` and
the running wphx. A later build with the same key reuses the receipt and says
so; anything else runs the PHP tools. Each case runs `wphx build` in one
plugin that `wphx new plugin` creates and reads which of the two happened from
the line wphx prints for the format-and-static-check stage. The expected lines
and reasons are written here by hand from PluginProjectBuild.hx.

Cases: the first build runs the tools and stores the result; the second build
reuses it (human and JSON output); one changed byte in an emitted PHP file
runs the tools; a record stored under another policy digest runs the tools; a
corrupt record runs the tools; a failing run stores nothing. The failing run
uses a `php` first on PATH that fails only for the gate's run.php and passes
every other call to the real `php`.
"""

from __future__ import annotations

import json
import os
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
RAN_LINE = "✓ format-and-static-check"
REUSED_LINE = (
    "✓ format-and-static-check: reused the last passing PHP quality result "
    "(same generated PHP, policy, tools, PHP and wphx)"
)
REUSED_REASON = (
    "reused the passing result of the pinned PHP quality gates for the same "
    "generated PHP, policy, tools, PHP and wphx"
)
KEY_FIELDS = [
    "composerLockSha256",
    "installedToolsSha256",
    "phpVersionSha256",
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

    def build(self, json_mode: bool = False, path: str | None = None) -> subprocess.CompletedProcess[str]:
        environment = dict(os.environ)
        if path is not None:
            environment["PATH"] = path
        return subprocess.run(
            self.executable + ["build"] + (["--json"] if json_mode else []),
            cwd=self.project,
            env=environment,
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

    def expect_build(self, name: str, line: str, extra: list[str] | None = None) -> subprocess.CompletedProcess[str]:
        result = self.build()
        problems = list(extra or [])
        if result.returncode != 0:
            problems.append(f"wphx build exited {result.returncode}: {result.stderr.strip()}")
        lines = result.stdout.splitlines()
        stage_lines = [value for value in lines if value.startswith(RAN_LINE)]
        if stage_lines != [line]:
            problems.append(f"format-and-static-check printed {stage_lines!r}, expected {[line]!r}")
        self.check(name, problems)
        return result

    def stored_key(self) -> dict[str, str]:
        record = json.loads(self.record.read_bytes())
        return record["key"]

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

    def set_version(self, version: str) -> None:
        source = self.site.read_text()
        start = source.index("WordPress.plugin(")
        end = source.index(");", start) + 2
        self.site.write_text(source[:start] + f'WordPress.plugin({{version: "{version}"}});' + source[end:])

    def run(self) -> None:
        self.expect_build("first build runs the PHP tools and stores the result", RAN_LINE)
        self.check("the stored record holds the key and a passing receipt", self.record_problems())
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
        key_before = self.stored_key()
        self.set_version("0.0.1")
        self.expect_build("one changed byte in emitted PHP runs the PHP tools", RAN_LINE)
        after = self.root_php.read_bytes()
        problems = []
        if len(before) != len(after) or sum(1 for a, b in zip(before, after) if a != b) != 1:
            problems.append("the emitted root PHP file did not change by exactly one byte")
        if self.stored_key()["stageSha256"] == key_before["stageSha256"]:
            problems.append("the stored stage digest did not change")
        self.check("the record now names the changed stage", problems + self.record_problems())
        self.expect_build("the next build reuses the new result", REUSED_LINE)

        # A record stored under another policy: the same canonical record with
        # only the key's policy digest changed.
        data = self.record.read_bytes()
        policy = self.stored_key()["policySha256"]
        other = ("0" if policy[0] != "0" else "1") + policy[1:]
        changed = data.replace(f'"policySha256":"{policy}"'.encode(), f'"policySha256":"{other}"'.encode())
        problems = []
        if changed.count(other.encode()) != 1 or canonical(json.loads(changed)) != changed:
            problems.append("could not write the record with another policy digest")
        self.record.write_bytes(changed)
        self.expect_build("a record of another policy runs the PHP tools", RAN_LINE, problems)
        self.check(
            "the record names the current policy again",
            [] if self.stored_key()["policySha256"] == policy else ["the stored policy digest was not replaced"],
        )

        self.record.write_bytes(b"{not json\n")
        self.expect_build("a corrupt record runs the PHP tools", RAN_LINE)
        self.check("the corrupt record is replaced", self.record_problems())

        # A failing run stores nothing: a php wrapper fails the gate's run.php.
        self.record.unlink()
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
        failed = self.build(path=str(wrapper_root) + os.pathsep + os.environ.get("PATH", ""))
        problems = []
        if failed.returncode != 6:
            problems.append(f"wphx build exited {failed.returncode}, expected 6")
        if not failed.stderr.startswith("wphx WPHX3400 [format-and-static-check]: ") or "deliberate PHP quality failure" not in failed.stderr:
            problems.append(f"unexpected diagnostic: {failed.stderr.strip()!r}")
        if self.record.exists():
            problems.append("a failing run stored a reuse record")
        self.check("a failing run stores nothing", problems)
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
