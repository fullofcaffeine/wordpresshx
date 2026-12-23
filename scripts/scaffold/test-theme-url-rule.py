#!/usr/bin/env python3
"""The theme reader's run-time URL check keeps exactly the URLs that the run-time rule admits.

A theme's generated template reader (`includes/TemplateLocals.php`) gives a
template record's `link` and `homeUrl` only when the URL, or what a
`post_link` or `home_url` filter returned in its place, passes the run-time
rule of `UrlRule.PATTERN`, the rule of the SDK's typed admin URLs too
(ADR-012, amendments of 2026-12-18). This check runs that PHP, from the
reviewed golden that scripts/scaffold/test-theme.py requires the build to
equal, over the URLs and other values below, and requires the verdicts
written by hand there. `Url.literal` checks a URL literal with the same rule
at compile time, so it also runs `Url.literalRejection` in the Haxe macro
interpreter (packages/cli/test/admin-urls/probe/UrlRuleProbe.hx) and
requires the same verdicts for the URLs that a Haxe string can hold. It
needs PHP and Haxe, and no WordPress; scripts/scaffold/test-theme.py takes the
kept URLs through WordPress 7.0's esc_url to Chromium.
"""

from __future__ import annotations

import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
READER = ROOT / "packages/cli/test/theme/expected/includes/TemplateLocals.php"
PROBE = ROOT / "packages/cli/test/admin-urls/probe"

# The kinds of link that an admitted URL can be, as a browser follows it from a page of the site: a path of the same
# site, a fragment of the same page, or an http(s) URL, written as the origin it goes to. "https://" alone, which
# has no host, is "no link".
PATH = "path"
FRAGMENT = "fragment"
# (URL, kind), written from the documented run-time rule: a URL is kept when it starts with https://, http://
# (in any letter case), a single / (not //) or #, holds only the bytes that esc_url keeps (letters, digits,
# -~+_.?#=!&;,/:%@$|*'()[] and bytes from 0x80) and no %0a, %0d, &# or &amp;#, and is at most 4,096 bytes long.
# The kind of a kept URL is written from the URL Standard; that of a refused one is False. This file checks only which
# URLs are kept. scripts/scaffold/test-theme.py gives the kept ones to WordPress 7.0's esc_url and compares their
# kinds with the links that Chromium resolves.
CASES = [
    ("https://example.test/a?b=1&c=2", "https://example.test"),
    ("http://example.test/2026/12/hello-world/", "http://example.test"),
    ("https://example.test/a?b=1&amp;c='d'(e)*[f]~g|h$i@j!k;l,m+n%20o%0b", "https://example.test"),
    ("HTTPS://EXAMPLE.TEST/A", "https://example.test"),
    ("http://example.test", "http://example.test"),
    ("HtTp://example.test", "http://example.test"),
    ("https://", "no link"),  # no host: a browser cannot parse it, so it goes nowhere
    ("https:///x", "https://x"),  # a browser skips the extra slash and reads x as the host
    ("/", PATH),
    ("/relative/path?x=1", PATH),
    ("/ünïcödé", PATH),
    ("/x\u2028y", PATH),  # LINE SEPARATOR, Unicode whitespace outside ASCII: bytes from 0x80 are kept
    ("#", FRAGMENT),
    ("#section", FRAGMENT),
    ("/&sol;other.test/x", PATH),  # a named reference: esc_url writes its & as &#038;, so it stays text
    ("/&amp;amp;#47;other.test/x", PATH),  # esc_url decodes one &amp; at most, which leaves &amp;#47;: text
    # Other admitted ways to put something between two slashes, none of which may leave "//other.test/x".
    ("/&Tab;/other.test/x", PATH),
    ("/&amp;sol;other.test/x", PATH),
    ("/&quot;/other.test/x", PATH),
    ("/;//other.test/x", PATH),
    ("/.//other.test/x", PATH),
    ("/" + "a" * 4095, PATH),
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
    # esc_url deletes a byte such as the quote or the %0a, or the browser decodes the reference, so that the link
    # would go to //other.test/x. The last is longer than 4,096 bytes.
    ('/"/other.test/x', False),
    ("/%0a/other.test/x", False),
    ("/&#47;other.test/x", False),
    ("/&#9;/other.test/x", False),
    ("/%0D/other.test/x", False),
    ("/&#x2f;other.test/x", False),
    # The esc_url of WordPress 6.8 and earlier decodes &amp; before a numeric reference, so &amp;#47; became &#047;.
    ("/&amp;#47;other.test/x", False),
    ("/&AMP;#x2f;other.test/x", False),
    ("/</other.test/x", False),
    ("/{/other.test/x", False),
    ("/^/other.test/x", False),
    ("/`/other.test/x", False),
    ("/" + "a" * 4096, False),
]
# Values that Haxe strings cannot hold, run in PHP only: bytes that are not UTF-8, which the rule reads as bytes,
# and a value of 2 MB, which the length bound refuses.
BYTE_CASES = [
    (b"/x\xff\xfe", PATH),
    (b"javascript:\xff", False),
    (b"/" + b"a" * 2_000_000, False),
]
# What a post_link or home_url filter can return in place of a string: each gives the empty link, not a TypeError.
NOT_STRINGS = ["null", "false", "7", "1.5"]

PHP = r"""<?php
declare(strict_types=1);
require $argv[1];
$url = new ReflectionMethod('Quiet\Press_Theme\TemplateLocals', 'url');
foreach (file($argv[2], FILE_IGNORE_NEW_LINES) as $line) {
	$value = (string) hex2bin(substr($line, 1));
	$kept = $url->invoke(null, $value);
	// The empty result is what a refused URL gives, also for the empty URL itself.
	echo $kept === '' ? 'rejected' : ($kept === $value ? 'kept' : 'changed'), "\n";
}
foreach (array(null, false, 7, 1.5) as $value) {
	echo $url->invoke(null, $value) === '' ? 'rejected' : 'kept', "\n";
}
"""


def main() -> None:
    expected = ["kept" if kept else "rejected" for _, kept in CASES + BYTE_CASES] + ["rejected"] * len(NOT_STRINGS)
    names = [repr(url[:40]) for url, _ in CASES + BYTE_CASES] + NOT_STRINGS
    with tempfile.TemporaryDirectory(prefix="wordpresshx-url-rule-") as raw:
        scratch = Path(raw)
        # One line per URL, "u" and its hex, so that the empty URL is a line too.
        inputs = scratch / "urls.hex"
        values = [url.encode("utf-8") for url, _ in CASES] + [url for url, _ in BYTE_CASES]
        inputs.write_text("".join("u" + value.hex() + "\n" for value in values), encoding="ascii")
        probe = scratch / "probe.php"
        probe.write_text(PHP, encoding="utf-8")
        php = subprocess.run(["php", str(probe), str(READER), str(inputs)], text=True, capture_output=True, check=False)
        if php.returncode != 0 or php.stderr:
            raise SystemExit(f"the PHP probe failed ({php.returncode}):\n{php.stdout}\n{php.stderr}")
        php_verdicts = php.stdout.splitlines()
        literal_inputs = scratch / "literal.hex"
        literal_inputs.write_text("".join("u" + url.encode("utf-8").hex() + "\n" for url, _ in CASES), encoding="ascii")
        haxe = subprocess.run(
            ["haxe", "-cp", str(ROOT / "packages/hxx/src"), "-cp", str(PROBE), "--macro", f"UrlRuleProbe.run('{literal_inputs}')"],
            text=True,
            capture_output=True,
            check=False,
        )
        if haxe.returncode != 0:
            raise SystemExit(f"the Haxe probe failed ({haxe.returncode}):\n{haxe.stdout}\n{haxe.stderr}")
        literal_verdicts = haxe.stdout.splitlines()
    if len(php_verdicts) != len(expected) or len(literal_verdicts) != len(CASES):
        raise SystemExit("a probe gave another number of verdicts than values")
    for name, written, verdict in zip(names, expected, php_verdicts):
        if verdict != written:
            raise SystemExit(f"{name}: written {written}, the reader's PHP {verdict}")
    for (url, kept), verdict in zip(CASES, literal_verdicts):
        if verdict != ("kept" if kept else "rejected"):
            raise SystemExit(f"{url[:40]!r}: written {'kept' if kept else 'rejected'}, Url.literal {verdict}")
    print(
        f"theme URL rule: the reader's PHP gives the written verdicts for {len(CASES) + len(BYTE_CASES)} URLs and "
        f"{len(NOT_STRINGS)} values that are not strings, and Url.literal gives them for the {len(CASES)} URLs"
    )


if __name__ == "__main__":
    sys.exit(main())
