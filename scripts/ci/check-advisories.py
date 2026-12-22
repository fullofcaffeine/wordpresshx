#!/usr/bin/env python3
"""Check the committed npm lock files against npm's known advisories.

Runs `npm audit` on each package-lock.json and fails on a high or critical
advisory that docs/security/wp70-build-tool-advisories.md does not accept. In
that document, a heading that names a lock file is followed by a table of
accepted advisories with the reason for each. An entry counts only for its own
lock file, package and advisory ID.

An accepted entry that npm no longer reports as high or critical is a warning:
remove it from the document. A registry error, or a report this script cannot
read, fails. npm repeats a failed request itself; nothing here tries again.

  python3 scripts/ci/check-advisories.py                        # every lock file
  python3 scripts/ci/check-advisories.py --changed-since HEAD^1 # a pull request

With --changed-since, only the lock files that changed are audited, or all of
them when the document or this script changed, so that a newly published
advisory fails main and not a pull request that has nothing to do with it.

Composer's one lock file is audited by scripts/php-quality/install.sh.
"""

from __future__ import annotations

import argparse
import json
import re
import subprocess
import sys
from pathlib import Path
from typing import NamedTuple

ROOT = Path(__file__).resolve().parents[2]
REVIEWED = "docs/security/wp70-build-tool-advisories.md"
SCRIPT = "scripts/ci/check-advisories.py"
AUDIT_SECONDS = 120

SHIPPED = "ships to users"
USER_BUILD = "build tools installed with wphx on a user's machine"
REPOSITORY = "used only in this repository"

# Where the packages of a lock file run. A lock file that is not named here
# counts as shipped. Packages that only devDependencies need are never
# installed by wphx build, so in these lock files they count as REPOSITORY.
BUILD_TIME = {
    "packages/gutenberg/build-tooling/package-lock.json": USER_BUILD,
    "packages/gutenberg/hxx-tooling/package-lock.json": REPOSITORY,
    "packages/gutenberg/tooling/package-lock.json": REPOSITORY,
    "packages/cli/browser-tooling/package-lock.json": REPOSITORY,
    "benchmarks/recipe-cards-php/package-lock.json": REPOSITORY,
}

COLUMNS = ["Package", "Path", "High advisories", "Why the vulnerable code is not reached"]
LOCK_HEADING = re.compile(r"^#+ `([^`]+package-lock\.json)`$")
ADVISORY = re.compile(r"GHSA(?:-[a-z0-9]{4}){3}")
SEVERITIES = ("info", "low", "moderate", "high", "critical")
BLOCKING = ("high", "critical")

# (package, advisory ID)
Key = tuple[str, str]


class Finding(NamedTuple):
    severity: str
    title: str
    where: str


class AuditError(Exception):
    """The audit gave no usable answer, or the reviewed document is malformed."""


def accepted_entries(document: str) -> dict[str, set[Key]]:
    """The accepted advisories of each lock file, from the document's tables."""
    accepted: dict[str, set[Key]] = {}
    lock: str | None = None
    rows = 0
    for number, line in enumerate(document.splitlines(), 1):
        if line.startswith("#"):
            heading = LOCK_HEADING.match(line)
            lock = heading.group(1) if heading else None
            rows = 0
            if lock is not None:
                if lock in accepted:
                    raise AuditError(f"{REVIEWED}:{number}: a second section for {lock}")
                accepted[lock] = set()
            continue
        if lock is None or not line.startswith("|"):
            continue
        cells = [cell.strip() for cell in line.strip().strip("|").split("|")]
        rows += 1
        if rows == 1:
            if cells != COLUMNS:
                raise AuditError(f"{REVIEWED}:{number}: the columns must be {COLUMNS}")
            continue
        if rows == 2:
            continue  # the line of dashes
        advisories = ADVISORY.findall(cells[2]) if len(cells) == len(COLUMNS) else []
        if not advisories or not all(cells):
            raise AuditError(f"{REVIEWED}:{number}: an entry needs a package, a path, advisory IDs and a reason")
        package = cells[0].split()[0].strip("`")
        for advisory in advisories:
            if (package, advisory) in accepted[lock]:
                raise AuditError(f"{REVIEWED}:{number}: {package} {advisory} is listed twice")
            accepted[lock].add((package, advisory))
    return accepted


def blocking_findings(lock: str, lock_text: str, status: int, output: str) -> dict[Key, Finding]:
    """The high and critical advisories in one `npm audit --json` report.

    npm exits 1 both when it finds advisories and when the registry fails, so
    only the report tells the two apart.
    """
    try:
        report = json.loads(output)
        if "error" in report:
            raise AuditError(f"npm audit failed: {report.get('message') or report['error']}")
        if status not in (0, 1) or report["auditReportVersion"] != 2:
            raise AuditError(f"unexpected npm audit report (exit status {status})")
        packages = json.loads(lock_text)["packages"]
        findings: dict[Key, Finding] = {}
        for vulnerability in report["vulnerabilities"].values():
            for via in vulnerability["via"]:
                if isinstance(via, str):
                    continue  # affected through another package, which has its own entry
                if via["severity"] not in SEVERITIES:
                    raise AuditError(f"unknown severity {via['severity']!r}")
                if via["severity"] not in BLOCKING:
                    continue
                advisory = ADVISORY.search(via["url"])
                if advisory is None:
                    raise AuditError(f"no advisory ID in {via['url']!r}")
                where = BUILD_TIME.get(lock, SHIPPED)
                if where == USER_BUILD and all(packages[node].get("dev") for node in vulnerability["nodes"]):
                    where = REPOSITORY
                title = " ".join(via["title"].split())
                findings[(via["name"], advisory.group())] = Finding(via["severity"], title, where)
        counts = report["metadata"]["vulnerabilities"]
        if not findings and any(counts[severity] for severity in BLOCKING):
            raise AuditError("the report counts high or critical packages but names no advisory for them")
        return findings
    except (AttributeError, KeyError, TypeError, ValueError) as error:
        raise AuditError(f"unreadable npm audit report (exit status {status}): {error!r}") from error


def compare(lock: str, findings: dict[Key, Finding], accepted: set[Key]) -> tuple[list[str], list[str]]:
    """Print the findings of a lock file; return its errors and its warnings."""
    errors: list[str] = []
    print(f"{lock}: {len(findings)} high or critical")
    for where in (SHIPPED, USER_BUILD, REPOSITORY):
        group = {key: finding for key, finding in sorted(findings.items()) if finding.where == where}
        if group:
            print(f"  {where}:")
        for key, finding in group.items():
            package, advisory = key
            verdict = "accepted" if key in accepted else "NOT REVIEWED"
            print(f"    {verdict}: {package} {advisory} ({finding.severity}) {finding.title}")
            if key not in accepted:
                errors.append(f"{lock}: unreviewed {finding.severity} advisory {advisory} in {package} ({where})")
    warnings = [
        f"{lock}: npm no longer reports {package} {advisory} as high or critical; remove it from {REVIEWED}"
        for package, advisory in sorted(accepted - findings.keys())
    ]
    return errors, warnings


def locks_to_audit(locks: list[str], changed: set[str]) -> list[str]:
    """The lock files to audit for a pull request that changed these paths."""
    if changed & {REVIEWED, SCRIPT}:
        return locks
    return [lock for lock in locks if lock in changed]


def git_paths(*arguments: str) -> list[str]:
    result = subprocess.run(["git", *arguments, "-z"], cwd=ROOT, text=True, stdout=subprocess.PIPE, check=True)
    return [path for path in result.stdout.split("\0") if path]


def npm_audit(lock: str) -> tuple[int, str]:
    # --include=dev overrides an omit=dev from NODE_ENV or an .npmrc. The
    # registry is npm's own because a mirror may not serve advisories. When npm
    # is set to be offline it asks nobody and reports no vulnerabilities.
    options = ["--include=dev", "--offline=false", "--registry=https://registry.npmjs.org/"]
    command = ["npm", "audit", "--json", *options]
    try:
        result = subprocess.run(
            command, cwd=(ROOT / lock).parent, text=True, stdout=subprocess.PIPE, timeout=AUDIT_SECONDS
        )
    except subprocess.TimeoutExpired as error:
        raise AuditError(f"npm audit gave no answer in {AUDIT_SECONDS} s") from error
    return result.returncode, result.stdout


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.split("\n", 1)[0])
    parser.add_argument("--changed-since", metavar="REVISION", help="audit only what changed since this revision")
    args = parser.parse_args()

    errors: list[str] = []
    warnings: list[str] = []
    committed = git_paths("ls-files")
    locks = [path for path in committed if Path(path).name == "package-lock.json"]
    errors += [
        f"{path}: npm reads this file instead of package-lock.json, so its audit would check the wrong packages"
        for path in committed
        if Path(path).name == "npm-shrinkwrap.json"
    ]
    try:
        accepted = accepted_entries((ROOT / REVIEWED).read_text(encoding="utf-8"))
    except AuditError as error:
        raise SystemExit(f"::error::{error}") from error
    errors += [f"{REVIEWED} names {lock}, which is not committed" for lock in accepted if lock not in locks]
    if args.changed_since:
        changed = git_paths("diff", "--name-only", "--no-renames", f"{args.changed_since}...HEAD")
        locks = locks_to_audit(locks, set(changed))
        if not locks:
            print("no npm lock file changed; the run on main audits all of them")
    for lock in locks:
        try:
            status, output = npm_audit(lock)
            findings = blocking_findings(lock, (ROOT / lock).read_text(encoding="utf-8"), status, output)
        except AuditError as error:
            errors.append(f"{lock}: {error}")
            continue
        lock_errors, lock_warnings = compare(lock, findings, accepted.get(lock, set()))
        errors += lock_errors
        warnings += lock_warnings

    for warning in warnings:
        print(f"::warning::{warning}")
    for error in errors:
        print(f"::error::{error}")
    sys.exit(1 if errors else 0)


if __name__ == "__main__":
    main()
