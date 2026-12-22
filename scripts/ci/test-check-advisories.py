#!/usr/bin/env python3
"""Test scripts/ci/check-advisories.py without the network.

fixtures/npm-audit-hxx-tooling.json is the output of `npm audit --json` (npm
10.9.4) for packages/gutenberg/hxx-tooling on 2026-12-22, unedited. Read by
hand, it has one high advisory, GHSA-wp8c-jm64-5g84 in parse5; jsdom and
@types/jsdom are high only through parse5, and the other five packages are
moderate. REGISTRY_ERROR is what the same npm printed, with exit status 1,
when no registry answered.
"""

from __future__ import annotations

import contextlib
import copy
import importlib.util
import io
import json
import subprocess
import sys
import unittest
from pathlib import Path
from unittest import mock

HERE = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location("check_advisories", HERE / "check-advisories.py")
check = importlib.util.module_from_spec(spec)
sys.modules[spec.name] = check
spec.loader.exec_module(check)

RECORDED = (HERE / "fixtures/npm-audit-hxx-tooling.json").read_text(encoding="utf-8")
REGISTRY_ERROR = """{
  "message": "request to http://127.0.0.1:9/-/npm/v1/security/audits/quick failed, reason: connect ECONNREFUSED 127.0.0.1:9",
  "error": {"summary": "", "detail": ""}
}"""
HXX = "packages/gutenberg/hxx-tooling/package-lock.json"
BUILD = "packages/gutenberg/build-tooling/package-lock.json"
CLI = "packages/cli/package-lock.json"
PARSE5 = ("parse5", "GHSA-wp8c-jm64-5g84")
DEV_LOCK = '{"packages": {"node_modules/parse5": {"dev": true}}}'
USER_LOCK = '{"packages": {"node_modules/parse5": {}}}'

TABLE = """| Package | Path | High advisories | Why the vulnerable code is not reached |
| --- | --- | --- | --- |
"""
ROW = "| parse5 7.3.0 | `jsdom` | GHSA-wp8c-jm64-5g84 | Parses only fixtures. |\n"


def section(lock: str, rows: str) -> str:
    return f"### `{lock}`\n\n{TABLE}{rows}\n"


def verdict(document: str, lock: str = HXX) -> tuple[list[str], list[str]]:
    """The errors and warnings for the recorded report, as if it came from lock."""
    findings = check.blocking_findings(lock, DEV_LOCK, 1, RECORDED)
    with contextlib.redirect_stdout(io.StringIO()):
        return check.compare(lock, findings, check.accepted_entries(document).get(lock, set()))


class Decision(unittest.TestCase):
    def test_reads_only_the_high_advisory(self) -> None:
        self.assertEqual(set(check.blocking_findings(HXX, DEV_LOCK, 1, RECORDED)), {PARSE5})

    def test_critical_counts_too(self) -> None:
        report = json.loads(RECORDED)
        report["vulnerabilities"]["parse5"]["via"][0]["severity"] = "critical"
        findings = check.blocking_findings(HXX, DEV_LOCK, 1, json.dumps(report))
        self.assertEqual([finding.severity for finding in findings.values()], ["critical"])

    def test_accepted_passes(self) -> None:
        self.assertEqual(verdict(section(HXX, ROW)), ([], []))

    def test_unreviewed_fails(self) -> None:
        errors, _ = verdict("no tables here\n")
        self.assertEqual(len(errors), 1)
        self.assertIn("unreviewed high advisory GHSA-wp8c-jm64-5g84 in parse5", errors[0])

    def test_removed_entry_fails(self) -> None:
        other = "| zod 3.23.8 | `a` | GHSA-mrhx-c7xc-m3w5 | Not run. |\n"
        self.assertEqual(verdict(section(HXX, ROW + other))[0], [])
        self.assertEqual(len(verdict(section(HXX, other))[0]), 1)

    def test_acceptance_does_not_spread(self) -> None:
        self.assertEqual(len(verdict(section(BUILD, ROW))[0]), 1, "another lock file")
        self.assertEqual(len(verdict(section(HXX, ROW.replace("parse5", "jsdom")))[0]), 1, "another package")
        self.assertEqual(len(verdict(section(HXX, ROW.replace("5g84", "5g85")))[0]), 1, "another advisory")

    def test_stale_entry_warns(self) -> None:
        errors, warnings = verdict(section(HXX, ROW + "| zod 3.23.8 | `a` | GHSA-mrhx-c7xc-m3w5 | Not run. |\n"))
        self.assertEqual(errors, [])
        self.assertEqual(len(warnings), 1)
        self.assertIn("zod GHSA-mrhx-c7xc-m3w5", warnings[0])

    def test_where_the_package_runs(self) -> None:
        def where(lock: str, lock_text: str) -> str:
            return check.blocking_findings(lock, lock_text, 1, RECORDED)[PARSE5].where

        self.assertEqual(where(HXX, DEV_LOCK), check.REPOSITORY)
        self.assertEqual(where(BUILD, USER_LOCK), check.USER_BUILD)
        self.assertEqual(where(BUILD, DEV_LOCK), check.REPOSITORY)
        self.assertEqual(where(CLI, USER_LOCK), check.SHIPPED)
        self.assertEqual(where("packages/new/package-lock.json", DEV_LOCK), check.SHIPPED)


class UnusableAnswer(unittest.TestCase):
    def rejects(self, output: str, status: int = 1) -> None:
        with self.assertRaises(check.AuditError):
            check.blocking_findings(HXX, DEV_LOCK, status, output)

    def changed(self, change) -> str:
        report = copy.deepcopy(json.loads(RECORDED))
        change(report)
        return json.dumps(report)

    def test_registry_error(self) -> None:
        with self.assertRaisesRegex(check.AuditError, "ECONNREFUSED"):
            check.blocking_findings(HXX, DEV_LOCK, 1, REGISTRY_ERROR)

    def test_timeout(self) -> None:
        stalled = mock.Mock(side_effect=subprocess.TimeoutExpired("npm", 1))
        with mock.patch.object(check.subprocess, "run", stalled), self.assertRaisesRegex(check.AuditError, "no answer"):
            check.npm_audit(HXX)

    def test_unreadable_output(self) -> None:
        for output in ("", "<html>502</html>", "[]", "null", "{}", RECORDED[:500]):
            with self.subTest(output=output[:20]):
                self.rejects(output)
                self.rejects(output, status=0)

    def test_unexpected_reports(self) -> None:
        self.rejects(RECORDED, status=2)
        self.rejects(self.changed(lambda report: report.update(auditReportVersion=3)))
        self.rejects(self.changed(lambda report: report.pop("metadata")))
        self.rejects(self.changed(lambda report: report.update(vulnerabilities={})))
        parse5 = lambda report: report["vulnerabilities"]["parse5"]["via"][0]  # noqa: E731
        self.rejects(self.changed(lambda report: parse5(report).update(severity="severe")))
        self.rejects(self.changed(lambda report: parse5(report).update(url="https://example.org/1")))


class Document(unittest.TestCase):
    def test_malformed_entries(self) -> None:
        for name, document in {
            "no reason": section(HXX, "| parse5 | `jsdom` | GHSA-wp8c-jm64-5g84 | |\n"),
            "no advisory": section(HXX, "| parse5 | `jsdom` | see npm | Not run. |\n"),
            "missing column": section(HXX, "| parse5 | GHSA-wp8c-jm64-5g84 | Not run. |\n"),
            "listed twice": section(HXX, ROW + ROW),
            "two sections": section(HXX, ROW) + section(HXX, ""),
            "other columns": section(HXX, ROW).replace("Path", "Owner"),
        }.items():
            with self.subTest(name), self.assertRaises(check.AuditError):
                check.accepted_entries(document)


class Run(unittest.TestCase):
    """main() with npm replaced: its exit status and what it prints."""

    def run_main(
        self,
        output: str,
        *arguments: str,
        changed: tuple[str, ...] = (),
        accepted: dict[str, set[tuple[str, str]]] | None = None,
        committed: tuple[str, ...] = (HXX, "README.md"),
    ) -> tuple[int, str, list[str]]:
        audited: list[str] = []

        def npm_audit(lock: str) -> tuple[int, str]:
            audited.append(lock)
            return 1, output

        def git_paths(command: str, *_: str) -> list[str]:
            return list(committed) if command == "ls-files" else list(changed)

        printed = io.StringIO()
        with mock.patch.object(check, "npm_audit", npm_audit), mock.patch.object(check, "git_paths", git_paths):
            with mock.patch.object(check, "accepted_entries", lambda _: accepted or {}), mock.patch("sys.argv", ["check", *arguments]):
                with contextlib.redirect_stdout(printed), self.assertRaises(SystemExit) as stopped:
                    check.main()
        return stopped.exception.code, printed.getvalue(), audited

    def test_exit_status(self) -> None:
        status, printed, _ = self.run_main(RECORDED)
        self.assertEqual(status, 1)
        self.assertIn("::error::", printed)
        status, printed, _ = self.run_main(REGISTRY_ERROR)
        self.assertEqual(status, 1)
        self.assertIn("ECONNREFUSED", printed)

    def test_acceptance_counts_for_its_lock_file(self) -> None:
        self.assertEqual(self.run_main(RECORDED, accepted={HXX: {PARSE5}})[0], 0)
        both = {"accepted": {BUILD: {PARSE5}}, "committed": (HXX, BUILD)}
        with mock.patch.object(Path, "read_text", lambda *_, **__: DEV_LOCK):
            status, printed, _ = self.run_main(RECORDED, **both)
        self.assertEqual((status, printed.count("::error::")), (1, 1))

    def test_stale_entry_does_not_fail(self) -> None:
        stale = {HXX: {PARSE5, ("zod", "GHSA-mrhx-c7xc-m3w5")}}
        status, printed, _ = self.run_main(RECORDED, accepted=stale)
        self.assertEqual((status, printed.count("::warning::")), (0, 1))

    def test_lock_files_npm_would_not_audit(self) -> None:
        accepted = {HXX: {PARSE5}}
        self.assertEqual(self.run_main(RECORDED, accepted={**accepted, "gone/package-lock.json": set()})[0], 1)
        shrinkwrap = (HXX, HXX.replace("package-lock", "npm-shrinkwrap"))
        self.assertEqual(self.run_main(RECORDED, accepted=accepted, committed=shrinkwrap)[0], 1)

    def test_pull_request_scope(self) -> None:
        since = ("--changed-since", "HEAD^1")
        self.assertEqual(self.run_main(RECORDED, *since, changed=("README.md",))[::2], (0, []))
        for changed in (HXX, check.REVIEWED, check.SCRIPT):
            with self.subTest(changed):
                self.assertEqual(self.run_main(RECORDED, *since, changed=(changed,))[::2], (1, [HXX]))


if __name__ == "__main__":
    unittest.main()
