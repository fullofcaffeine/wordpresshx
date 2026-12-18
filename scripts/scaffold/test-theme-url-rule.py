#!/usr/bin/env python3
"""The theme reader's run-time URL check keeps exactly the URLs that Url.literal admits.

A theme's generated template reader (`includes/TemplateLocals.php`) gives a
template record's `link` and `homeUrl` only when the URL passes the rule of
`Url.literal` (ADR-012, amendment of 2026-12-18). This check runs that PHP,
from the reviewed golden that scripts/scaffold/test-theme.py requires the
build to equal, and `Url.literalRejection` in the Haxe macro interpreter
(packages/cli/test/theme/url-rule/UrlRuleProbe.hx) over the same URLs, and
requires both to give the verdict written by hand below. It needs PHP and
Haxe, and no WordPress.
"""

from __future__ import annotations

import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
READER = ROOT / "packages/cli/test/theme/expected/includes/TemplateLocals.php"
PROBE = ROOT / "packages/cli/test/theme/url-rule"

# (URL, kept), written from Url.literal's documented rule: a URL is kept when it starts with
# https://, http:// (in any letter case), a single / (not //) or #, and holds no ASCII space or
# control character (U+0000 to U+0020, U+007F) and no backslash.
CASES = [
    ("https://example.test/a?b=1&c=2", True),
    ("HTTPS://EXAMPLE.TEST/A", True),
    ("http://example.test", True),
    ("HtTp://example.test", True),
    ("https://", True),
    ("https:///x", True),
    ("/", True),
    ("/relative/path?x=1", True),
    ("/ünïcödé", True),
    ("/x\u2028y", True),  # LINE SEPARATOR, Unicode whitespace outside ASCII: the rule refuses only ASCII
    ("#", True),
    ("#section", True),
    ("", False),
    ("//other.test/x", False),
    ("/\\other.test", False),
    ("https://example.test\\x", False),
    ("javascript:alert(1)", False),
    ("JaVaScRiPt:alert(1)", False),
    ("data:text/html,x", False),
    ("mailto:a@example.test", False),
    ("?query=1", False),
    ("example.test/x", False),
    ("ftp://example.test", False),
    ("https://a b", False),
    ("https://a\tb", False),
    ("https://a\nb", False),
    (" /x", False),
    ("\u00a0/x", False),  # NO-BREAK SPACE first: none of the four starts
    ("\x00/x", False),
    ("/x\x00", False),
    ("/x\x1f", False),
    ("/x\x7f", False),
]

PHP = r"""<?php
declare(strict_types=1);
require $argv[1];
$url = new ReflectionMethod('Quiet\Press\TemplateLocals', 'url');
foreach (file($argv[2], FILE_IGNORE_NEW_LINES) as $line) {
	if ($line === '') {
		continue;
	}
	$value = (string) hex2bin(substr($line, 1));
	$kept = $url->invoke(null, $value);
	// The empty result is what a refused URL gives, also for the empty URL itself.
	echo $kept === '' ? 'rejected' : ($kept === $value ? 'kept' : 'changed'), "\n";
}
echo $url->invoke(null, false) === '' ? 'false-rejected' : 'false-kept', "\n";
"""


def main() -> None:
    expected = ["kept" if kept else "rejected" for _, kept in CASES]
    with tempfile.TemporaryDirectory(prefix="wordpresshx-url-rule-") as raw:
        scratch = Path(raw)
        inputs = scratch / "urls.hex"
        # One line per URL, "u" and its hex, so that the empty URL is a line too.
        inputs.write_text("".join("u" + url.encode("utf-8").hex() + "\n" for url, _ in CASES), encoding="ascii")
        probe = scratch / "probe.php"
        probe.write_text(PHP, encoding="utf-8")
        php = subprocess.run(["php", str(probe), str(READER), str(inputs)], text=True, capture_output=True, check=False)
        if php.returncode != 0 or php.stderr:
            raise SystemExit(f"the PHP probe failed ({php.returncode}):\n{php.stdout}\n{php.stderr}")
        php_verdicts = php.stdout.splitlines()
        if php_verdicts[-1] != "false-rejected":
            raise SystemExit("the reader kept false, which WordPress gives for a post without a permalink")
        haxe = subprocess.run(
            ["haxe", "-cp", str(ROOT / "packages/hxx/src"), "-cp", str(PROBE), "--macro", f"UrlRuleProbe.run('{inputs}')"],
            text=True,
            capture_output=True,
            check=False,
        )
        if haxe.returncode != 0:
            raise SystemExit(f"the Haxe probe failed ({haxe.returncode}):\n{haxe.stdout}\n{haxe.stderr}")
        haxe_verdicts = haxe.stdout.splitlines()
    if len(haxe_verdicts) != len(CASES) or len(php_verdicts) != len(CASES) + 1:
        raise SystemExit("a probe gave another number of verdicts than URLs")
    for index, (url, _) in enumerate(CASES):
        if php_verdicts[index] != expected[index] or haxe_verdicts[index] != expected[index]:
            raise SystemExit(f"{url!r}: written {expected[index]}, PHP {php_verdicts[index]}, Url.literal {haxe_verdicts[index]}")
    print(f"theme URL rule: {len(CASES)} URLs and false, the reader's PHP and Url.literal agree with the written verdicts")


if __name__ == "__main__":
    sys.exit(main())
