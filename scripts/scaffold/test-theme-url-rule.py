#!/usr/bin/env python3
"""The theme reader's run-time URL check keeps exactly the URLs that the run-time rule admits.

A theme's generated template reader (`includes/TemplateLocals.php`) gives a
template record's `link` and `homeUrl` only when the URL, or what a
`post_link` or `home_url` filter returned in its place, passes the run-time
rule of `UrlRule.PATTERN`, the rule of the SDK's typed admin URLs too
(ADR-012, amendments of 2026-12-18 and 2026-12-24). This check runs that PHP, from the
reviewed golden that scripts/scaffold/test-theme.py requires the build to
equal, over the URLs and other values below, and requires the exact results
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

# The kinds of link that an admitted URL can be, as a browser follows it from a page of the site: a path or a query of
# the same site, a fragment of the same page, an http(s) URL, written as the origin it goes to, or a mail, phone or
# message link, written as its scheme. "https://" alone, which has no host, is "no link".
PATH = "path"
FRAGMENT = "fragment"
# (URL, kind), written from the documented run-time rule: a URL is kept when it starts with https://, http://, mailto:,
# tel:, sms: (in any letter case), a single / (not //), ? or #, or is a PHP file such as index.php, holds only the bytes
# that esc_url keeps (letters, digits, -~+_.?#=!&;,/:%@$|*'()[] and bytes from 0x80) and, outside the host, spaces, but
# no %0a, %0d, &# or &amp;#, and is at most 8,192 bytes long.
# For a query, fragment or relative PHP link, /? must precede the first raw colon.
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
    # WordPress discards the link at a raw colon unless /? comes before the first colon.
    ("#a:b", False),
    (" \t#a:b\n", False),
    ("#:~:text=hello", False),
    ("#a:b/?c", False),
    ("#a?b:c", False),
    ("#a/b:c", False),
    ("#a%3Ab", FRAGMENT),
    ("#x/?y:z", FRAGMENT),
    ("#a/?:c", FRAGMENT),
    ("?at=10:30", False),
    ("?at=10%3A30", PATH),
    ("?q=/?at=10:30", PATH),
    ("index.php?at=10:30", False),
    ("index.php/?at=10:30", PATH),
    ("index.php?at=10%3A30", PATH),
    ("/posts/10:30", PATH),
    ("https://example.test:8080/notes", "https://example.test:8080"),
    ("/&sol;other.test/x", PATH),  # a named reference: esc_url writes its & as &#038;, so it stays text
    ("/&amp;amp;#47;other.test/x", PATH),  # esc_url decodes one &amp; at most, which leaves &amp;#47;: text
    # Other admitted ways to put something between two slashes, none of which may leave "//other.test/x".
    ("/&Tab;/other.test/x", PATH),
    ("/&amp;sol;other.test/x", PATH),
    ("/&quot;/other.test/x", PATH),
    ("/;//other.test/x", PATH),
    ("/.//other.test/x", PATH),
    ("/" + "a" * 8191, PATH),
    # A query or a PHP file is relative to the page. The name is one that esc_url knows: it writes http:// before others.
    ("?paged=2", PATH),
    ("?", PATH),
    ("?//other.test/x", PATH),
    ("index.php", PATH),
    ("index.php?p=3", PATH),
    ("index.php#top", PATH),
    ("index.php//other.test/x", PATH),
    ("Admin-Post.PHP/x", PATH),
    ("mailto:a@example.test?subject=Hi there&body=b", "mailto:"),
    ("MailTo:a@example.test", "mailto:"),
    ("mailto:javascript:alert(1)", "mailto:"),
    ("mailto:;//other.test/x", "mailto:"),
    ("tel:+1 (555) 0100", "tel:"),
    ("sms:+15550100?body=hi", "sms:"),
    # A space, which esc_url and a browser write as %20, so it does not join what is around it.
    ("/my file.pdf", PATH),
    ("/ /other.test/x", PATH),
    ("/  //other.test/x", PATH),
    ("https://example.test/a b?c d#e f", "https://example.test"),
    ("#a b", FRAGMENT),
    ("", False),
    ("//other.test/x", False),
    ("/\\other.test", False),
    ("https://example.test\\x", False),
    ("javascript:alert(1)", False),
    ("JaVaScRiPt:alert(1)", False),
    ("data:text/html,x", False),
    ("mailto :a@example.test", False),
    ("mailto", False),
    ("mailto:a?body=b%0Ac", False),
    ("tel:1\n2", False),
    ("mailto&colon;a@example.test", False),
    ("example.test/x", False),
    ("recipes/", False),
    # A start that is not only the name of a PHP file: a scheme, a second dot, or a byte that esc_url's own test refuses.
    ("index.php:alert(1)", False),
    ("index.php;//other.test/x", False),
    ("index.phpx", False),
    ("index.php other", False),
    ("other.test.php", False),
    ("a_b.php", False),
    (".php", False),
    ("java script:alert(1)", False),
    ("java\tscript:alert(1)", False),
    ("vbscript:x", False),
    ("feed:javascript:alert(1)", False),
    ("ftp://example.test", False),
    ("https://a b", False),
    ("https://a\tb", False),
    ("https://a\nb", False),
    ("https://a /b", False),  # a space in the host, which no browser can open
    ("https://a b.test/", False),
    # What is around a URL is taken away before the check, so what is left must pass it. A browser takes away more, and
    # tabs and line breaks in a URL too: each of these is a link to other.test or a script there.
    (" //other.test/x", False),
    ("\n//other.test/x\n", False),
    ("\t/\\other.test/x", False),
    (" \\\\other.test/x", False),
    ("\r\n javascript:alert(1)", False),
    ("\x01javascript:alert(1)", False),
    ("\x01/x", False),
    ("\x0c/x", False),
    ("/\t/other.test/x", False),
    ("/\n/other.test/x", False),
    ("/\r/other.test/x", False),
    ("/ \n/other.test/x", False),
    ("/x \t y", False),
    (" ", False),
    ("\u00a0/x", False),  # NO-BREAK SPACE first: none of the starts
    ("\x00/x", False),
    ("/x\x00", False),
    ("/x\x1f", False),
    ("/x\x7f", False),
    # esc_url deletes a byte such as the quote or the %0a, or the browser decodes the reference, so that the link
    # would go to //other.test/x. The last is longer than 8,192 bytes.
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
    ("/{x}", False),  # esc_url would write /x
    ("/x%0Ay", False),  # esc_url would write /xy
    ("/" + "a" * 8192, False),
]
# (text, URL, kind): white space around a URL, such as in an option, is taken away, and the rest is the URL that the
# rule checked. In a literal it is an error.
TRIMMED = [
    (" /x", "/x", PATH),
    ("/x ", "/x", PATH),
    ("\r\n\t https://example.test/a b \n", "https://example.test/a b", "https://example.test"),
    ("https://example.test\n", "https://example.test", "https://example.test"),
    ("https://example.test ", "https://example.test", "https://example.test"),
    ("index.php \n", "index.php", PATH),
    (" ?paged=2 ", "?paged=2", PATH),
    (" #a/?b:c ", "#a/?b:c", FRAGMENT),
    ("\nmailto:a@example.test\n", "mailto:a@example.test", "mailto:"),
    (" / /other.test/x ", "/ /other.test/x", PATH),
    ("/" + "a" * 8190 + " ", "/" + "a" * 8190, PATH),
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
	echo 'u', bin2hex($url->invoke(null, $value)), "\n";
}
foreach (array(null, false, 7, 1.5) as $value) {
	echo 'u', bin2hex($url->invoke(null, $value)), "\n";
}
"""


def main() -> None:
    # (what the filter returned, what the reader gives): the empty text for a refused URL.
    texts = [(url.encode("utf-8"), url.encode("utf-8") if kind else b"") for url, kind in CASES]
    texts += [(text.encode("utf-8"), url.encode("utf-8")) for text, url, _ in TRIMMED]
    texts += [(url, url if kind else b"") for url, kind in BYTE_CASES]
    expected = [result for _, result in texts] + [b""] * len(NOT_STRINGS)
    names = [repr(text[:40]) for text, _ in texts] + NOT_STRINGS
    literals = [(url, bool(kind)) for url, kind in CASES] + [(text, False) for text, _, _ in TRIMMED]
    with tempfile.TemporaryDirectory(prefix="wordpresshx-url-rule-") as raw:
        scratch = Path(raw)
        # One line per URL, "u" and its hex, so that the empty URL is a line too.
        inputs = scratch / "urls.hex"
        inputs.write_text("".join("u" + text.hex() + "\n" for text, _ in texts), encoding="ascii")
        probe = scratch / "probe.php"
        probe.write_text(PHP, encoding="utf-8")
        php = subprocess.run(["php", str(probe), str(READER), str(inputs)], text=True, capture_output=True, check=False)
        if php.returncode != 0 or php.stderr:
            raise SystemExit(f"the PHP probe failed ({php.returncode}):\n{php.stdout}\n{php.stderr}")
        results = [bytes.fromhex(line[1:]) for line in php.stdout.splitlines()]
        literal_inputs = scratch / "literal.hex"
        literal_inputs.write_text("".join("u" + url.encode("utf-8").hex() + "\n" for url, _ in literals), encoding="ascii")
        haxe = subprocess.run(
            ["haxe", "-cp", str(ROOT / "packages/hxx/src"), "-cp", str(PROBE), "--macro", f"UrlRuleProbe.run('{literal_inputs}')"],
            text=True,
            capture_output=True,
            check=False,
        )
        if haxe.returncode != 0:
            raise SystemExit(f"the Haxe probe failed ({haxe.returncode}):\n{haxe.stdout}\n{haxe.stderr}")
        literal_verdicts = haxe.stdout.splitlines()
    if len(results) != len(expected) or len(literal_verdicts) != len(literals):
        raise SystemExit("a probe gave another number of results than values")
    for name, written, result in zip(names, expected, results):
        if result != written:
            raise SystemExit(f"{name}: written {written[:60]!r}, the reader's PHP {result[:60]!r}")
    for (url, kept), verdict in zip(literals, literal_verdicts):
        if verdict != ("kept" if kept else "rejected"):
            raise SystemExit(f"{url[:40]!r}: written {'kept' if kept else 'rejected'}, Url.literal {verdict}")
    print(
        f"theme URL rule: the reader's PHP gives the written results for {len(texts)} URLs and "
        f"{len(NOT_STRINGS)} values that are not strings, and Url.literal gives the written verdicts for {len(literals)} URLs"
    )


if __name__ == "__main__":
    sys.exit(main())
