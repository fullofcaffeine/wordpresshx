#!/usr/bin/env bash
# Server HXX rendered by real WordPress 7.0.
#
# Compiles the Haxe-only fixture plugin in fixtures/server-hxx through
# reflaxe.php, packages it with the WordPress profile's module-graph packager,
# installs and activates it on a fresh checksum-pinned WordPress 7.0/MySQL
# site, and calls its markup functions in a fresh request, including
# conditional markup and lists with hostile items. WordPress' own escaping
# functions run. The expected HTML below is written by hand from
# the documented behavior of esc_html, esc_attr, esc_url, and wp_kses_post,
# never copied from this implementation's output.
set -euo pipefail

package_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
repository_root="$(git -C "${package_root}" rev-parse --show-toplevel)"
compose_file="${repository_root}/docker/wordpress/compose.yml"
temporary_parent="$(cd "${TMPDIR:-/tmp}" && pwd -P)"
temporary_root="$(mktemp -d "${temporary_parent}/wordpresshx-server-hxx-wordpress.XXXXXX")"
project_name="${WORDPRESSHX_COMPOSE_PROJECT_NAME:-wordpresshx-server-hxx}"
plugin="wordpresshx-reflaxe-module-proof/wordpresshx-reflaxe-module-proof.php"

if [[ ! "${project_name}" =~ ^[a-z0-9][a-z0-9_-]*$ ]]; then
	echo "invalid WORDPRESSHX_COMPOSE_PROJECT_NAME: ${project_name}" >&2
	exit 2
fi
for command_name in docker python3; do
	if ! command -v "${command_name}" >/dev/null 2>&1; then
		echo "server HXX WordPress proof requires ${command_name}" >&2
		exit 1
	fi
done
docker info >/dev/null
docker compose version >/dev/null

# shellcheck source=packages/hxx/scripts/server-hxx-build.sh
source "${package_root}/scripts/server-hxx-build.sh"

compose=(
	docker compose
	--project-name "${project_name}"
	--file "${compose_file}"
	--profile mysql
)
cleanup() {
	"${compose[@]}" down --volumes --remove-orphans >&2 || true
	rm -rf -- "${temporary_root}"
}
trap cleanup EXIT

graph_root="${temporary_root}/graph"
package_output="${temporary_root}/package"
server_hxx_compile_fixture "${graph_root}"
python3 "${repository_root}/compiler/wordpress/scripts/package-reflaxe-module-graph.py" \
	--graph-root "${graph_root}" \
	--output-root "${package_output}"
python3 - "${package_output}/wordpresshx-reflaxe-module-proof.zip" "${temporary_root}/extracted" <<'PY'
import sys
import zipfile
from pathlib import Path, PurePosixPath

archive_path = Path(sys.argv[1])
output_root = Path(sys.argv[2])
with zipfile.ZipFile(archive_path) as archive:
    for info in archive.infolist():
        relative = PurePosixPath(info.filename)
        if relative.is_absolute() or any(part in {"", ".", ".."} for part in relative.parts):
            raise SystemExit(f"unsafe package entry: {info.filename}")
        destination = output_root.joinpath(*relative.parts)
        destination.parent.mkdir(parents=True, exist_ok=True)
        destination.write_bytes(archive.read(info))
PY

python3 "${repository_root}/scripts/docker/check-image-lock.py" >&2
"${compose[@]}" down --volumes --remove-orphans >&2
bash "${repository_root}/scripts/ci/fetch.sh" "${compose[@]}" pull mysql wordpress-mysql >&2
python3 "${repository_root}/scripts/wordpress/verify-distribution.py" >&2
python3 "${repository_root}/scripts/wordpress/start-containers.py" "${compose[@]}" up --detach --wait --wait-timeout 180 mysql wordpress-mysql >&2

# shellcheck source=scripts/wordpress/wait-for-wordpress.sh
source "${repository_root}/scripts/wordpress/wait-for-wordpress.sh"
wait_for_wordpress 120 "${compose[@]}" exec --no-TTY wordpress-mysql

install_json="$("${compose[@]}" exec --no-TTY wordpress-mysql \
	php -d error_reporting=-1 -d display_errors=1 /opt/wordpresshx/install.php)"
"${compose[@]}" cp \
	"${temporary_root}/extracted/wordpresshx-reflaxe-module-proof" \
	"wordpress-mysql:/var/www/html/wp-content/plugins/wordpresshx-reflaxe-module-proof" >&2
"${compose[@]}" cp \
	"${repository_root}/fixtures/server-hxx/runtime/probe.php" \
	"wordpress-mysql:/opt/wordpresshx/server-hxx-probe.php" >&2
activation_json="$("${compose[@]}" exec --no-TTY wordpress-mysql \
	php -d error_reporting=-1 -d display_errors=1 \
	/opt/wordpresshx/server-hxx-probe.php activate "${plugin}")"
render_json="$("${compose[@]}" exec --no-TTY wordpress-mysql \
	php -d error_reporting=-1 -d display_errors=1 \
	/opt/wordpresshx/server-hxx-probe.php render "${plugin}")"

python3 - "${repository_root}/docker/images.lock.json" "${install_json}" "${activation_json}" "${render_json}" <<'PY'
import json
import re
import sys

lock_path, install_raw, activation_raw, render_raw = sys.argv[1:]
images = json.load(open(lock_path, encoding="utf-8"))["images"]
install = json.loads(install_raw)
activation = json.loads(activation_raw)
render = json.loads(render_raw)

if install != {"freshInstall": True, "installed": True, "seed": "sdk-090"}:
    raise SystemExit(f"unexpected install result: {install!r}")
if activation != {"active": True, "error": None, "outputBytes": 0}:
    raise SystemExit(f"unexpected activation result: {activation!r}")
if render.pop("active") is not True or render.pop("classLoaded") is not True:
    raise SystemExit(f"plugin was not active in a fresh request: {render!r}")
if render.pop("wordpressVersion") != "7.0":
    raise SystemExit(f"unexpected WordPress version: {render!r}")


def page(page_class: str, title: str, href: str) -> str:
    """TodoCard.page with already-escaped parts, as written in TodoCard.hx."""
    return f'<main class="{page_class}"><h1>{title}</h1><a href="{href}">Open task</a></main>'


# The fixed part of TodoCard.card, escaped by the compiler from the source text
# `Tom &amp; Jerry's "list" &lt;draft&gt;` and the literal href, with
# disabled={true} written as a bare attribute and hidden={false} left out.
CARD_BODY = (
    "<p>Tom &amp; Jerry's \"list\" &lt;draft&gt;</p><hr>"
    '<a href="/todos?view=all&amp;sort=new">All tasks</a>'
    '<button type="button" disabled>Done</button>'
)

# The probe's hostile inputs after esc_html or esc_attr, which write
# & < > " ' as &amp; &lt; &gt; &quot; &#039; and leave other characters.
HOSTILE_TEXT = "&lt;script&gt;alert(&quot;x&quot;)&lt;/script&gt; &amp; &#039;q&#039;"
HOSTILE_ATTRIBUTE = "x&quot; onmouseover=&quot;alert(1)"
HOSTILE_NESTED = "&lt;img src=x onerror=alert(1)&gt;"
HOSTILE_CAPTION = "&quot;&gt;&lt;script&gt;alert(1)&lt;/script&gt;"


def card(title: str, label: str) -> str:
    """TodoCard.card with already-escaped parts."""
    return (
        f'<article class="todo-card" aria-label="{label}" data-state="open">'
        f"<h2>{title}</h2>" + CARD_BODY + "</article>"
    )


def todo_list(heading: str, remaining: str, body: str, show_done: bool) -> str:
    """TodoList.list with already-escaped parts; body is the <ul> or the empty state."""
    done_link = '<a href="/todos?view=done">Show done</a>' if show_done else ""
    return f'<section class="todo-list"><h2>{heading} ({remaining} left)</h2>{body}{done_link}</section>'


def item(attribute: str, text: str) -> str:
    """One <li> of TodoList.list: the title through esc_attr, then esc_html."""
    return f'<li class="todo" data-title="{attribute}">{text}</li>'


expected = {
    # esc_html: & < > " ' become &amp; &lt; &gt; &quot; &#039;.
    "hostileText": page(
        "plain",
        "&lt;script&gt;alert(&quot;x&quot;)&lt;/script&gt; &amp; &#039;q&#039;",
        "/todos/7",
    ),
    # esc_attr: the quote that would end the attribute becomes &quot;.
    "hostileAttribute": page("x&quot; onmouseover=&quot;alert(1)", "Title", "/todos/7"),
    # esc_url: a scheme outside wp_allowed_protocols() yields an empty URL,
    # whatever its letter case.
    "urlJavascript": page("plain", "Title", ""),
    "urlJavascriptMixedCase": page("plain", "Title", ""),
    "urlData": page("plain", "Title", ""),
    # esc_url drops " < > (not URL characters), then prefixes http:// to a
    # value with no scheme that does not start with / # or ?. Nothing can
    # leave the attribute.
    "urlAttributeBreakout": page("plain", "Title", "http://scriptalert(1)/script"),
    # esc_url keeps an allowed URL and writes & as &#038; for display.
    "urlSafeAbsolute": page("plain", "Title", "https://example.test/todos/7?mode=edit&#038;from=hxx"),
    # Safe values render unchanged.
    "safePage": page("todo-page", "Buy milk", "/todos/7"),
    # esc_html does not encode an existing character reference a second time.
    "safeEncodedText": page("todo-page", "Fish &amp; Chips", "/todos/7"),
    "safeCard": (
        '<article class="todo-card" aria-label="Groceries" data-state="open">'
        "<h2>Buy milk</h2>" + CARD_BODY + "</article>"
    ),
    # Nested markup: the hostile title reaches card's aria-label (esc_attr)
    # and its <h2> (esc_html) through another ServerMarkup function.
    "withNoteHostile": (
        '<section class="todo-note">'
        '<article class="todo-card" aria-label="&lt;img src=x onerror=alert(1)&gt;" data-state="open">'
        "<h2>&lt;img src=x onerror=alert(1)&gt;</h2>" + CARD_BODY + "</article>"
        '<div class="note"><em>ok</em></div>'
        '<a href="https://example.test/help">Help</a>'
        "</section>"
    ),
    # action and src are URL positions (esc_url: a javascript: URL becomes
    # empty); alt, aria-label, and data-state are ordinary attributes
    # (esc_attr: the quote that would end the attribute becomes &quot;).
    "photoFormHostile": (
        '<form class="photo" action="" method="post" data-state="x&quot; onmouseover=&quot;alert(1)">'
        '<img src="" alt="&quot;&gt;&lt;script&gt;alert(1)&lt;/script&gt;">'
        '<button type="submit" aria-label="&quot;&gt;&lt;script&gt;alert(1)&lt;/script&gt;">Save</button>'
        "</form>"
    ),
    "photoFormSafe": (
        '<form class="photo" action="https://example.test/photos?save=1&#038;next=2" method="post" data-state="ready">'
        '<img src="/uploads/milk.png" alt="Photo of milk">'
        '<button type="submit" aria-label="Photo of milk">Save</button>'
        "</form>"
    ),
    # wp_kses_post keeps <strong>, removes the <script> tags but not their
    # text, removes the onclick attribute, and strips the javascript: scheme
    # from href. The card is ServerMarkup and is written unchanged. esc_url
    # keeps the Url.literal help link unchanged.
    "withNote": (
        '<section class="todo-note">'
        '<article class="todo-card" aria-label="Buy milk" data-state="open">'
        "<h2>Buy milk</h2>" + CARD_BODY + "</article>"
        '<div class="note"><strong>kept</strong>alert(1)<a href="alert(2)">link</a></div>'
        '<a href="https://example.test/help">Help</a>'
        "</section>"
    ),
    # Every list item goes through esc_attr (data-title) and esc_html (text);
    # the heading through esc_html; the Int count is written in decimal.
    "listHostile": todo_list(
        HOSTILE_TEXT,
        "3",
        "<ul>"
        + item(HOSTILE_TEXT, HOSTILE_TEXT)
        + item(HOSTILE_ATTRIBUTE, HOSTILE_ATTRIBUTE)
        + item(HOSTILE_NESTED, HOSTILE_NESTED)
        + "</ul>",
        True,
    ),
    # Neither esc_html nor esc_attr encodes an existing reference twice.
    "listSafe": todo_list(
        "Today",
        "2",
        "<ul>" + item("Buy milk", "Buy milk") + item("Fish &amp; Chips", "Fish &amp; Chips") + "</ul>",
        True,
    ),
    # remaining == 0 selects the empty state; the titles are not written.
    "listAllDone": todo_list("Today", "0", '<p class="empty">All done</p>', False),
    "listNoItems": todo_list("Today", "2", "<ul></ul>", False),
    "listNegativeCount": todo_list("Today", "-1", "<ul>" + item("x", "x") + "</ul>", False),
    "badgeDone": f'<span class="badge">Done: {HOSTILE_TEXT}</span>',
    "badgeLate": f'<span class="badge"><strong>Late:</strong> {HOSTILE_NESTED}</span>',
    # The state is only compared, never written.
    "badgeOther": '<span class="badge">Plain</span>',
    # The loop body reads the Bool and the Int parameter, and each tag also
    # reaches TodoCard.card's aria-label (esc_attr) and <h2> (esc_html).
    "tagsHighlighted": (
        '<div class="tags" data-limit="fixed">'
        f"<strong>{HOSTILE_CAPTION}</strong><small>-5</small>" + card(HOSTILE_CAPTION, HOSTILE_CAPTION)
        + "<strong>ok</strong><small>-5</small>" + card("ok", "ok")
        + "</div>"
    ),
    "tagsPlain": (
        '<div class="tags" data-limit="fixed">'
        f"<span>{HOSTILE_ATTRIBUTE}</span><small>0</small>" + card(HOSTILE_ATTRIBUTE, HOSTILE_ATTRIBUTE)
        + "</div>"
    ),
    # {if (remaining > 0) remaining else label}: the count in decimal, or
    # the label through esc_html; {for (tag in tags) tag} joins the tags,
    # each through esc_html.
    "summaryCount": '<p class="summary">2: a&lt;b&gt;</p>',
    "summaryLabel": f'<p class="summary">{HOSTILE_TEXT}: </p>',
    # Nested loops: each row through esc_attr (data-row) and esc_html, each
    # column through esc_html, for every pair.
    "gridHostile": (
        '<div class="grid">'
        f'<ul data-row="{HOSTILE_ATTRIBUTE}"><li>{HOSTILE_ATTRIBUTE}-1</li><li>{HOSTILE_ATTRIBUTE}-{HOSTILE_NESTED}</li></ul>'
        f'<ul data-row="r"><li>r-1</li><li>r-{HOSTILE_NESTED}</li></ul>'
        "</div>"
    ),
    # A <for> over a list of records: the count from the list's length, each
    # row's state through esc_attr and its id and title through esc_html, and
    # "done" only for the row whose state is "done". esc_html keeps an entity
    # that is already encoded (&amp;). A state outside the enum, which only a
    # PHP caller can pass, is still escaped.
    "rowsHostile": (
        f'<section class="todo-rows"><h2>{HOSTILE_TEXT} (3)</h2><ol>'
        f'<li data-state="done">1. {HOSTILE_NESTED} <em>done</em></li>'
        '<li data-state="open">-2. Fish &amp; Chips</li>'
        f'<li data-state="{HOSTILE_ATTRIBUTE}">3. Plain</li>'
        "</ol></section>"
    ),
    "rowsEmpty": '<section class="todo-rows"><h2>Today (0)</h2><p class="empty">Nothing yet</p></section>',
    "wrapperEmpty": "",
    "wrapperZero": '<div class="todo-wrapper"><h3>Count</h3>0</div>',
    "wrapperContent": f'<div class="todo-wrapper"><h3>{HOSTILE_TEXT}</h3><p>Kept</p></div>',
    # A record's fields, read where the record is: the ValidatedUrl field
    # through esc_url (a javascript: URL becomes empty), the String field
    # through esc_html, and the BlockContent field written as it is.
    "linkedHostile": (
        f'<article class="todo-linked"><h2><a href="">{HOSTILE_TEXT}</a></h2>'
        "<p>Rendered <em>content</em></p></article>"
    ),
    "linkedSafe": (
        '<article class="todo-linked"><h2><a href="https://example.test/todos/7?mode=edit&#038;from=hxx">'
        "Buy milk</a></h2></article>"
    ),
    # The same fields in each record of a list. esc_url keeps a
    # protocol-relative URL (it starts with /), which Url.literal would
    # refuse: a run-time producer of ValidatedUrl must check that rule
    # before the value reaches markup. It drops " < > from the caption and
    # prefixes http:// to what is left.
    "linkedListHostile": (
        '<ul class="todo-linked-list">'
        f'<li><a href="//other.test/x">{HOSTILE_NESTED}</a><figure>kept</figure></li>'
        '<li><a href="http://scriptalert(1)/script">Fish &amp; Chips</a></li>'
        "</ul>"
    ),
    "linkedListEmpty": '<ul class="todo-linked-list"></ul>',
}

if set(render) != set(expected):
    raise SystemExit(f"rendered cases differ: {sorted(render)} != {sorted(expected)}")
failures = [
    f"{name}:\n  expected {expected[name]!r}\n  actual   {render[name]!r}"
    for name in sorted(expected)
    if render[name] != expected[name]
]
if failures:
    raise SystemExit("WordPress rendered different HTML:\n" + "\n".join(failures))
# Whatever the input, no case may contain a script element, a javascript:
# URL, or a real event-handler attribute (a quote-delimited on...= value).
executable = re.compile(r"<script|javascript:|\son[a-z]+\s*=\s*[\"']", re.IGNORECASE)
for name, html in render.items():
    match = executable.search(html)
    if match:
        raise SystemExit(f"{name} kept executable markup {match.group(0)!r}: {html!r}")

print(json.dumps({
    "check": "wordpresshx-server-hxx-wordpress-v1",
    "cases": sorted(expected),
    "outcome": "passed",
    "databaseImage": images["mysql"]["reference"],
    "wordpressImage": images["wordpress70Php84"]["reference"],
}, indent=2, sort_keys=True))
PY

cleanup
trap - EXIT
