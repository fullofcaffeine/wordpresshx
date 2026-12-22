#!/usr/bin/env python3
"""Fail when a built plugin or theme ZIP holds a secret.

  python3 scripts/security/scan-built-zips.py <zip>...

It unpacks each ZIP and scans the bytes with the pinned gitleaks and the
repository's .gitleaks.toml. The checks that build ZIPs in CI run it on them
before they install them. It names the file, line and rule of each finding and
never prints the secret.

Every file is scanned twice: under its own name, because some rules read only
files of one type (the Freemius key rule, only .php), and as files/<number>,
because gitleaks skips some names, such as *.svg and bootstrap*.js. A
`gitleaks:allow` comment in a built file does not count.

It also fails when gitleaks is missing or another version, and when a ZIP is
unreadable, holds no bytes, or holds a file that is not text: gitleaks skips
binary files, so such a file would pass without a scan.
"""

from __future__ import annotations

import json
import re
import shutil
import subprocess
import sys
import tempfile
import zipfile
from pathlib import Path

CONFIG = Path(__file__).resolve().parents[2] / ".gitleaks.toml"
LEAKS_FOUND = 3


def fail(message: str) -> None:
    raise SystemExit(f"[zip-secrets] ERROR: {message}")


def pinned_gitleaks() -> str:
    pinned = re.search(r'^minVersion = "([0-9.]+)"$', CONFIG.read_text(encoding="utf-8"), re.MULTILINE)
    if pinned is None:
        fail(".gitleaks.toml names no minVersion")
    command = shutil.which("gitleaks")
    if command is None:
        fail(f"gitleaks {pinned[1]} is required")
    found = subprocess.run([command, "version"], text=True, capture_output=True, check=False).stdout.strip()
    if found != pinned[1]:
        fail(f"expected gitleaks {pinned[1]}, found {found or 'none'}")
    return command


def unpack(package: Path, scratch: Path) -> dict[str, str]:
    """Write each file of the ZIP to scratch twice; return the ZIP's name for each written path."""
    names: dict[str, str] = {}
    size = 0
    (scratch / "files").mkdir()
    try:
        with zipfile.ZipFile(package) as archive:
            for number, entry in enumerate(entry for entry in archive.infolist() if not entry.is_dir()):
                data = archive.read(entry)
                try:
                    text = data.decode("utf-8")
                except UnicodeDecodeError:
                    text = "\0"
                if "\0" in text:
                    fail(f"{package.name}: {entry.filename} is not UTF-8 text, and gitleaks does not scan binary files")
                size += len(data)
                numbered = scratch / "files" / str(number)
                numbered.write_bytes(data)
                named = Path(archive.extract(entry, scratch / "named"))
                for path in (numbered, named):
                    names[path.relative_to(scratch).as_posix()] = entry.filename
    except (OSError, RuntimeError, NotImplementedError, zipfile.BadZipFile) as error:
        fail(f"cannot read {package.name}: {error}")
    if size == 0:
        fail(f"{package.name} holds no bytes to scan")
    return names


def findings(gitleaks: str, package: Path) -> list[str]:
    with tempfile.TemporaryDirectory(prefix="wordpresshx-zip-secrets-") as raw:
        root = Path(raw).resolve()
        scratch = root / "zip"
        scratch.mkdir()
        names = unpack(package, scratch)
        report = root / "report.json"
        # Run inside the folder, so that no rule or allowlist sees the path that leads to it.
        command = [gitleaks, "dir", ".", "--config", str(CONFIG), "--gitleaks-ignore-path", str(root), "--ignore-gitleaks-allow"]
        command += ["--redact", "--no-banner", "--exit-code", str(LEAKS_FOUND), "--report-format", "json", "--report-path", str(report)]
        result = subprocess.run(command, cwd=scratch, text=True, capture_output=True, check=False)
        if result.returncode not in (0, LEAKS_FOUND):
            fail(f"gitleaks failed on {package.name} ({result.returncode}):\n{result.stderr}")
        leaks = json.loads(report.read_text(encoding="utf-8"))
        if bool(leaks) != (result.returncode == LEAKS_FOUND):
            fail(f"gitleaks' report on {package.name} does not match its exit status {result.returncode}")
        return sorted({f"{names[leak['File']]}:{leak['StartLine']}: {leak['RuleID']}" for leak in leaks})


def main() -> None:
    packages = [Path(argument) for argument in sys.argv[1:]]
    if not packages:
        raise SystemExit("usage: scan-built-zips.py <zip>...")
    gitleaks = pinned_gitleaks()
    failed = False
    for package in packages:
        found = findings(gitleaks, package)
        failed = failed or bool(found)
        for finding in found:
            print(f"[zip-secrets] {package.name}: secret in {finding}", file=sys.stderr)
        if not found:
            print(f"[zip-secrets] {package.name}: no secrets found", file=sys.stderr)
    if failed:
        fail("a built ZIP holds a secret; remove it from the project's source, and revoke it if it is real")


if __name__ == "__main__":
    main()
