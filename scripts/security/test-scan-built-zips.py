#!/usr/bin/env python3
"""Check that scan-built-zips.py reports a secret wherever it is in a ZIP, and fails when it cannot scan.

The credentials are made up and put together at run time, so that the
repository's own secret scan does not find them here.
"""

from __future__ import annotations

import os
import subprocess
import sys
import tempfile
import zipfile
import zlib
from pathlib import Path

SCANNER = Path(__file__).resolve().parent / "scan-built-zips.py"
VALUE = "z9Qp2Lm8Vx4Nc7Rt" + "1Ks6Yw3Hb0Df5GjU"
FREEMIUS = "sk_" + "Zq7Lm2Vx9Nc4Rt8Ks" + "1Yw6Hb3Df0Gj"

CLEAN = {
    "demo/demo.php": "<?php\n/* Plugin Name: Demo */\n",
    "demo/editor/editor.js": '(()=>{"use strict";console.log("demo")})();\n',
    "demo/css/theme.css": "body { color: #123456; }\n",
}

# (the file with the secret, its text, the finding)
PLANTED = (
    ("demo/demo.php", f"<?php\n$api_key = '{VALUE}';\n", "demo/demo.php:2: generic-api-key"),
    ("demo/editor/editor.js", f'(()=>{{const e={{apiKey:"{VALUE}"}};console.log(e)}})();\n', "demo/editor/editor.js:1: generic-api-key"),
    ("demo/css/theme.css", f"/* api_key = {VALUE} */\n", "demo/css/theme.css:1: generic-api-key"),
    # Names that gitleaks skips by default.
    ("demo/icon.svg", f"<svg><!-- api_key = {VALUE} --></svg>\n", "demo/icon.svg:1: generic-api-key"),
    ("demo/bootstrap.min.js", f'var apiKey="{VALUE}";\n', "demo/bootstrap.min.js:1: generic-api-key"),
    # A comment that tells gitleaks to pass over the line.
    ("demo/allowed.php", f"<?php\n$api_key = '{VALUE}'; // gitleaks" + ":allow\n", "demo/allowed.php:2: generic-api-key"),
    # A rule that reads only .php files.
    ("demo/freemius.php", f"<?php\n$options = array( 'secret_key' => '{FREEMIUS}' );\n", "demo/freemius.php:2: freemius-secret-key"),
)

# One long line after a short one, as in a minified bundle, with the key across each place where gitleaks (125,000 bytes)
# or the scanner (90,000 and 80,000) ends or starts a part of the file.
for edge in (80_000, 90_000, 125_000, 160_000, 170_000, 250_000):
    head = "//\n" + "a();" * ((edge - 23) // 4)
    PLANTED += (("demo/editor/editor.js", f'{head}k={{apiKey:"{VALUE}"}};{"a();" * 20_000}\n', "demo/editor/editor.js:2: generic-api-key"),)
# Text that starts as a binary format does, which gitleaks skips.
PLANTED += (("demo/css/theme.css", f"MZ {{}}\n/* api_key = {VALUE} */\n", "demo/css/theme.css:2: generic-api-key"),)


def write_zip(path: Path, files: dict[str, str | bytes]) -> Path:
    # wphx compresses the files of its ZIPs.
    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED) as archive:
        for name, content in files.items():
            archive.writestr(name, content)
    return path


def scan(*packages: Path, path: str | None = None) -> tuple[int, str]:
    environment = {**os.environ, "PATH": os.environ["PATH"] if path is None else path}
    result = subprocess.run([sys.executable, str(SCANNER), *map(str, packages)], env=environment, text=True, capture_output=True, check=False)
    return result.returncode, result.stdout + result.stderr


def expect(label: str, answer: tuple[int, str], status: int, *texts: str) -> None:
    returned, output = answer
    secrets = [secret for secret in (VALUE, FREEMIUS) if secret in output]
    if returned != status or secrets or not all(text in output for text in texts):
        # The output may hold a secret here, so say only that.
        shown = "output withheld: it holds the planted secret" if secrets else output
        raise SystemExit(f"[zip-secrets-test] ERROR: {label}: exit {returned}, expected {status} and {texts}:\n{shown}")


def main() -> None:
    with tempfile.TemporaryDirectory(prefix="wordpresshx-zip-secrets-test-") as raw:
        scratch = Path(raw)
        clean = write_zip(scratch / "clean.zip", CLEAN)
        expect("a clean ZIP", scan(clean), 0, "clean.zip: no secrets found")
        for number, (name, content, finding) in enumerate(PLANTED):
            planted = write_zip(scratch / f"planted-{number}.zip", {**CLEAN, name: content})
            expect(f"a secret in {name}", scan(planted), 1, f"planted-{number}.zip: secret in {finding}")
            expect(f"a clean ZIP after a secret in {name}", scan(planted, clean), 1, finding)

        expect("no ZIP", scan(), 1, "usage:")
        expect("a missing ZIP", scan(scratch / "absent.zip"), 1, "cannot read absent.zip")
        expect("an empty ZIP", scan(write_zip(scratch / "empty.zip", {})), 1, "empty.zip holds no bytes")
        expect("a ZIP of an empty file", scan(write_zip(scratch / "blank.zip", {"demo/a.php": ""})), 1, "blank.zip holds no bytes")
        broken = scratch / "broken.zip"
        broken.write_bytes(clean.read_bytes()[:-30])
        expect("a cut ZIP", scan(broken), 1, "cannot read broken.zip")
        damaged = scratch / "damaged.zip"
        damaged.write_bytes(clean.read_bytes().replace(zlib.crc32(CLEAN["demo/demo.php"].encode()).to_bytes(4, "little"), bytes(4)))
        expect("a ZIP with a wrong checksum", scan(damaged), 1, "cannot read damaged.zip")
        # The first compressed byte follows the 30-byte header and the name; 0xff starts no valid block.
        damaged_data = bytearray(clean.read_bytes())
        damaged_data[30 + len(next(iter(CLEAN)))] = 0xFF
        damaged.write_bytes(damaged_data)
        expect("a ZIP with damaged compressed data", scan(damaged), 1, "cannot read damaged.zip")
        expect("a binary file", scan(write_zip(scratch / "binary.zip", {**CLEAN, "demo/key.p12": b"\x30\x82\xff"})), 1, "demo/key.p12 is not UTF-8 text")

        expect("a NUL byte", scan(write_zip(scratch / "nul.zip", {**CLEAN, "demo/a.css": "a\0b"})), 1, "demo/a.css is not UTF-8 text")

        tools = scratch / "bin"
        tools.mkdir()
        expect("no gitleaks", scan(clean, path=str(tools)), 1, "gitleaks 8.30.0 is required")
        other = tools / "gitleaks"
        other.write_text("#!/bin/sh\necho 8.0.0\n", encoding="utf-8")
        other.chmod(0o755)
        expect("another gitleaks", scan(clean, path=str(tools)), 1, "expected gitleaks 8.30.0, found 8.0.0")
        # The right version that then fails.
        other.write_text('#!/bin/sh\n[ "$1" = version ] && echo 8.30.0 && exit 0\nexit 1\n', encoding="utf-8")
        expect("a gitleaks that fails", scan(clean, path=str(tools)), 1, "gitleaks failed on clean.zip")
    print(f"[zip-secrets-test] {len(PLANTED)} planted secrets reported; unscannable ZIPs and scanners refused")


if __name__ == "__main__":
    main()
