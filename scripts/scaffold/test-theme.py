#!/usr/bin/env python3
"""A classic WordPress theme written only in Haxe, built by wphx and run in real WordPress 7.0.

The theme, Quiet Press (packages/cli/test/theme/project), declares
`WordPress.theme` with an `Index` and a `Single` template, a header and a
footer, and a hand-written stylesheet. The compiled wphx CLI given as the
first argument builds it. The script then checks:

1. the build: every generated PHP file and style.css against a golden
   reviewed by hand (packages/cli/test/theme/expected), the folder's file
   list and the ZIP's entries against a list written by hand, a second build
   with the same ZIP bytes, and no template dispatcher or HXX code in any
   file (no template_include, template_redirect, locate_template,
   load_template, tink_hxx or component registry); a plan rewritten by a
   project macro, and an admin link in the footer's markup, each stop the
   build with their error and write nothing;
2. in a fresh WordPress 7.0/MySQL site from the repository's pinned images:
   - the ZIP installs through Theme_Upgrader, as Appearance > Themes >
     Upload Theme does, with ZipArchive and again with PclZip, with exactly
     the built files;
   - switch_theme() activates it with no theme error and no output, and
     WordPress reads the header values written below;
   - the template hierarchy picks single.php for a post and index.php for
     the home page and for a page (the observer mu-plugin reads
     template_include, and returns it unchanged);
   - each page's HTML, with whitespace between tags removed, equals the
     HTML of the same request with Quiet Press Twin, the same theme written
     by hand in PHP (packages/cli/test/theme/twin);
   - fragments written by hand: a <script> title is text, texturized quotes
     stay single entities, the content's blocks are rendered, the skip link
     and main#content are there, and the_content runs once on a post page
     and never on the home page, whose record has no `content`;
   - a post_link filter that returns `javascript:alert(1)`, the
     protocol-relative `//other.test/x`, `/"/other.test/x` or
     `/&#47;other.test/x` gives `href=""`, where the hand-written twin's
     esc_url() writes `//other.test/x` for the second and third, and keeps
     the character reference of the last (as `&#047;`), which the browser
     decodes to `/`;
   - a loop_start hook that prints writes its output inside main#content
     before the template's markup on the home page, and before the article
     on a post page (see "Print order" in the CLI README);
   - WP_DEBUG reports no notice, warning, deprecation or _doing_it_wrong;
   - in Chromium (the pinned Playwright image), axe-core finds no serious or
     critical WCAG 2 A/AA violation on the home page and a post, at 1280 and
     390 pixels, the skip link takes the first Tab, nothing overflows
     sideways and the landmarks are in order (theme-playwright.mjs);
   - deleting the theme as Appearance > Themes does removes its folder.

Every expected value is written by hand from the theme's source, WordPress
7.0 behavior, and the twin.
"""

from __future__ import annotations

import http.client
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import zipfile
from importlib import import_module
from pathlib import Path

SCRIPT_DIRECTORY = Path(__file__).resolve().parent
sys.path.insert(0, str(SCRIPT_DIRECTORY))
plugin_blocks = import_module("test-plugin-blocks")
settings_lane = import_module("test-plugin-settings")

ROOT = Path(__file__).resolve().parents[2]
FIXTURE = ROOT / "packages/cli/test/theme"
SLUG = "quiet-press"
TWIN = "quiet-press-twin"
HOST = "wordpress-mysql"
PROBE = "/opt/wordpresshx/theme-wordpress.php"
PLAYWRIGHT_IMAGE = "mcr.microsoft.com/playwright@sha256:6446946a1d9fd62d9ae501312a2d76a43ee688542b21622056a372959b65d63d"
NODE_MODULES = ROOT / "packages/gutenberg/build-tooling/node_modules"

# The theme folder, written by hand: the native files wphx generates and the
# reflaxe.php classes of the four markup functions.
THEME_FILES = [
    "css/theme.css",
    "footer.php",
    "functions.php",
    "header.php",
    "includes/TemplateLocals.php",
    "includes/autoload.php",
    "includes/markup/modules/5_quiet/5_press/6_markup/10_SiteFooter/10_SiteFooter.php",
    "includes/markup/modules/5_quiet/5_press/6_markup/10_SiteHeader/10_SiteHeader.php",
    "includes/markup/modules/5_quiet/5_press/6_markup/7_Article/7_Article.php",
    "includes/markup/modules/5_quiet/5_press/6_markup/7_Listing/7_Listing.php",
    "index.php",
    "single.php",
    "style.css",
]
GOLDENS = [
    "style.css",
    "functions.php",
    "header.php",
    "footer.php",
    "index.php",
    "single.php",
    "includes/TemplateLocals.php",
    "includes/autoload.php",
]
DISPATCH = re.compile(
    r"template_include|template_redirect|locate_template|load_template|tink[._/]hxx|hxx[._/]_internal|coconut|virtual.?dom|component.?registry|template.?resolver",
    re.IGNORECASE,
)
# The seeded title whose quotes wptexturize turns into curly ones.
QUOTED = "It's \"quoted\""
OBSERVED = re.compile(r"\n<!-- wphx-observed (\{.*\}) -->\n$")


def require(condition: bool, message: str) -> None:
    if not condition:
        raise SystemExit(message)


def run(command: list[str], **options) -> subprocess.CompletedProcess[str]:
    result = subprocess.run(command, text=True, capture_output=True, check=False, **options)
    require(result.returncode == 0, f"{' '.join(command)} failed ({result.returncode}):\n{result.stdout}\n{result.stderr}")
    return result


def build(cli: list[str], parent: Path) -> Path:
    run([*cli, "new", "plugin", SLUG, "--project", str(parent), "--json"])
    project = parent / SLUG
    shutil.copytree(FIXTURE / "project", project, dirs_exist_ok=True)
    result = run([*cli, "build", "--project", str(project), "--json"])
    events = [json.loads(line) for line in result.stdout.splitlines()]
    quality = next(event for event in events if event.get("stage") == "format-and-static-check" and event.get("event") == "stage-completed")
    require(quality["status"] == "passed", f"generated PHP quality gate did not pass: {quality!r}")
    require(any(event.get("event") == "build-published" for event in events), "the theme build published nothing")
    return project


def check_build(cli: list[str], project: Path) -> dict[str, object]:
    folder = project / "build/wordpress" / SLUG
    files = sorted(str(path.relative_to(folder)) for path in folder.rglob("*") if path.is_file())
    require(files == THEME_FILES, f"the theme folder holds {files!r}")
    for name in GOLDENS:
        expected = (FIXTURE / "expected" / name).read_bytes()
        require((folder / name).read_bytes() == expected, f"{name} differs from its reviewed golden")
    require((folder / "css/theme.css").read_bytes() == (FIXTURE / "project/assets/theme.css").read_bytes(), "css/theme.css is not the stylesheet as written")
    archive = project / "dist" / f"{SLUG}.zip"
    with zipfile.ZipFile(archive) as opened:
        entries = opened.namelist()
        require(entries == [f"{SLUG}/{name}" for name in THEME_FILES], f"the ZIP holds {entries!r}")
        for name in THEME_FILES:
            require(opened.read(f"{SLUG}/{name}") == (folder / name).read_bytes(), f"the ZIP's {name} differs from the folder's")
    for name in THEME_FILES:
        match = DISPATCH.search((folder / name).read_text(encoding="utf-8"))
        require(match is None, f"{name} holds {match.group(0) if match else ''!r}")
    first = archive.read_bytes()
    tampered = reject_tampered_plans(cli, project)
    admin_links = reject_admin_links(cli, project)
    run([*cli, "build", "--project", str(project), "--json"])
    require(archive.read_bytes() == first, "a second build gave other ZIP bytes")
    return {"files": len(files), "goldens": len(GOLDENS), "tamperedPlans": tampered, "adminLinks": admin_links}


# A test-only project macro that rewrites the theme plan after WordPress.theme wrote it, as a project macro could.
TAMPER_MACRO = """package quiet.press;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr.Field;
import sys.io.File;
#end

final class Tamper {
\t#if macro
\tpublic static function install(from:String, to:String):Array<Field> {
\t\tContext.onGenerate(_ -> {
\t\t\tfinal path = Context.definedValue("wordpress-hx-plan-output");
\t\t\tfinal plan = File.getContent(path);
\t\t\tif (plan.indexOf(from) < 0) {
\t\t\t\tContext.error("tamper target is missing from the plan", Context.currentPos());
\t\t\t}
\t\t\tFile.saveContent(path, StringTools.replace(plan, from, to));
\t\t});
\t\treturn Context.getBuildFields();
\t}
\t#end
}
"""

# (text in the plan WordPress.theme wrote, replacement, the WPHX3301 problem the theme plan reader reports).
PLAN_TAMPERING = (
    # A star and a slash would end the comment of style.css that holds the theme header.
    ('"name":"Quiet Press"', '"name":"Quiet */ Press"', "theme name is not a safe printable ASCII header value"),
    # Index renders the posts of the Loop, never one post.
    ('"kind":"posts","parameter":"posts"', '"kind":"post","parameter":"posts"', "theme index template takes post, which its place does not give"),
    # A field the reader has no template tag for.
    ('"fields":["date","id","link","title"]', '"fields":["date","id","link","secret","title"]', "theme plan field is not a value a template can read"),
)


def snapshot(project: Path) -> dict[str, bytes]:
    return {str(path.relative_to(project)): path.read_bytes() for root in ("build", "dist") for path in (project / root).rglob("*") if path.is_file()}


def reject_tampered_plans(cli: list[str], project: Path) -> int:
    """wphx refuses a rewritten theme plan before it writes anything."""
    site = project / "src/quiet/press/Site.hx"
    tamper = project / "src/quiet/press/Tamper.hx"
    good = site.read_text(encoding="utf-8")
    before = snapshot(project)
    tamper.write_text(TAMPER_MACRO, encoding="utf-8")
    try:
        for original, replacement, problem in PLAN_TAMPERING:
            site.write_text(good.replace("final class Site {", f"@:build(quiet.press.Tamper.install('{original}', '{replacement}'))\nfinal class Site {{"), encoding="utf-8")
            result = subprocess.run([*cli, "build", "--project", str(project), "--json"], text=True, capture_output=True, check=False)
            require(result.returncode == 6, f"a plan rewritten to {replacement!r} built ({result.returncode}):\n{result.stdout}")
            diagnostics = [json.loads(line)["payload"]["diagnostic"] for line in result.stdout.splitlines() if json.loads(line).get("event") == "diagnostic"]
            require(
                [(item["code"], item["problem"]) for item in diagnostics] == [("WPHX3301", problem)],
                f"a plan rewritten to {replacement!r} gave {diagnostics!r}",
            )
            require(snapshot(project) == before, f"a plan rewritten to {replacement!r} changed the build")
    finally:
        tamper.unlink()
        site.write_text(good, encoding="utf-8")
    return len(PLAN_TAMPERING)


# (import, link, code and problem): an admin link of the plugin API in the theme's footer. A theme has no settings
# pages and no post types of its own, so each names a class that is not declared; without the empty lists that
# PluginMarkupCompiler passes, the markup compile stopped with the WPHX7015 defect instead.
ADMIN_LINKS = (
    (
        "wordpresshx.WordPress.SettingsPage",
        "SettingsPage.url(quiet.press.Site)",
        "WPHX7327",
        "`SettingsPage.url` names the class `quiet.press.Site`, which `settings` of `WordPress.plugin` does not list as a "
        "settings class.",
    ),
    (
        "wordpresshx.WordPress.PostTypes",
        "PostTypes.newUrl(quiet.press.Site)",
        "WPHX7980",
        "`PostTypes.newUrl` post type `quiet.press.Site` names the class `quiet.press.Site`, which `postTypes` of "
        "`WordPress.plugin` does not declare as a post type.",
    ),
)


def reject_admin_links(cli: list[str], project: Path) -> int:
    """An admin link in the theme's markup stops the build at its line, before anything is written."""
    footer = project / "src/quiet/press/markup/SiteFooter.hx"
    good = footer.read_text(encoding="utf-8")
    before = snapshot(project)
    try:
        for imported, link, code, problem in ADMIN_LINKS:
            linked = good.replace("package quiet.press.markup;\n", f"package quiet.press.markup;\n\nimport {imported};\n")
            linked = linked.replace("<p>{site.name} is written", f"<p><a href={{{link}}}>{{site.name}}</a> is written")
            require(linked.count(link) == 1, f"the footer fixture no longer has the text that {link} replaces")
            footer.write_text(linked, encoding="utf-8")
            result = subprocess.run([*cli, "build", "--project", str(project), "--json"], text=True, capture_output=True, check=False)
            require(result.returncode == 6, f"a footer with {link} built ({result.returncode}):\n{result.stdout}")
            diagnostics = [json.loads(line)["payload"]["diagnostic"] for line in result.stdout.splitlines() if json.loads(line).get("event") == "diagnostic"]
            require([(item["code"], item["problem"]) for item in diagnostics] == [(code, problem)], f"a footer with {link} gave {diagnostics!r}")
            require(snapshot(project) == before, f"a footer with {link} changed the build")
    finally:
        footer.write_text(good, encoding="utf-8")
    return len(ADMIN_LINKS)


class Site:
    """The theme lane's WordPress 7.0 site, reached at http://wordpress-mysql."""

    def __init__(self, inner) -> None:
        self.inner = inner
        self.project = inner.compose[3]

    def php(self, *arguments: str) -> dict[str, object]:
        """One mode of the probe, run as www-data, the web server's user, as the Appearance screens run."""
        result = run([*self.inner.compose, "exec", "--no-TTY", "--user", "www-data", "wordpress-mysql", "php", "-d", "display_errors=1", PROBE, *arguments])
        return json.loads(result.stdout)

    def get(self, path: str) -> tuple[int, dict[str, str], str]:
        connection = http.client.HTTPConnection("127.0.0.1", self.inner.port(), timeout=30)
        connection.request("GET", path, headers={"Host": HOST})
        response = connection.getresponse()
        body = response.read().decode("utf-8")
        headers = {name.lower(): value for name, value in response.getheaders()}
        connection.close()
        return response.status, headers, body


def observed(body: str) -> tuple[str, dict[str, object]]:
    """The page without the observer's comment, and what the observer recorded."""
    match = OBSERVED.search(body)
    require(match is not None, f"the page has no observer comment:\n{body[-500:]}")
    return body[: match.start()], json.loads(match.group(1))


def normalized(html: str) -> str:
    """The HTML without whitespace between tags, with the twin's folder name read as the theme's."""
    return re.sub(r">\s+<", "><", html.replace(TWIN, SLUG)).strip()


def body_of(html: str) -> str:
    """The normalized <body> of a page, for a failure message."""
    text = normalized(html)
    return text[text.find("<body") :]


def page(site: Site, path: str, template: str, status: int = 200) -> tuple[str, dict[str, object]]:
    answered, headers, body = site.get(path)
    require(answered == status, f"{path} answered {answered}, expected {status}")
    require(headers.get("x-wordpresshx-template") == template, f"{path} rendered {headers.get('x-wordpresshx-template')!r}, expected {template}")
    html, record = observed(body)
    require(record["notices"] == [], f"{path} reported {record['notices']!r}")
    return html, record


def install(site: Site, archive: Path) -> dict[str, object]:
    site.inner.copy(archive, f"/tmp/{SLUG}.zip")
    results = {}
    for extractor in ("ziparchive", "pclzip"):
        installed = site.php("install", f"/tmp/{SLUG}.zip", extractor)
        require(
            installed == {"result": True, "error": None, "stylesheet": SLUG, "files": THEME_FILES, "outputBytes": 0},
            f"the {extractor} install gave {installed!r}",
        )
        results[extractor] = installed["result"]
        if extractor == "ziparchive":
            deleted = site.php("delete", SLUG)
            require(deleted["result"] is True and deleted["exists"] is False, f"deleting the first install gave {deleted!r}")
    return results


def activate(site: Site) -> None:
    activated = site.php("activate", SLUG)
    require(
        activated
        == {
            "stylesheet": SLUG,
            "template": SLUG,
            "errors": None,
            "outputBytes": 0,
            "name": "Quiet Press",
            "description": "A quiet reading theme, written in Haxe.",
            "version": "1.0.0",
            "author": "WordPressHx project",
            "textDomain": SLUG,
            "requiresWP": "7.0",
            "requiresPHP": "7.4",
            "updateUri": "false",
        },
        f"activation gave {activated!r}",
    )


def requests_of(ids: dict[str, int], links: dict[str, str]) -> list[tuple[str, str, int]]:
    """Each request with the template WordPress 7.0's hierarchy picks for it in a theme that has only index.php
    and single.php, and its status: single.php for a single post of any post type (single-<type>.php and
    single.php come before singular.php and index.php), index.php for everything else, also a 404 (404.php is
    missing)."""
    return [
        ("/", "index.php", 200),  # the home page of posts: home.php, then index.php
        (f"/?p={ids['Hello & welcome']}", "single.php", 200),
        (links["A book"], "single.php", 200),  # a post of the post type wphx_book: single-wphx_book.php, then single.php
        (f"/?page_id={ids['About']}", "index.php", 200),  # a page: page.php, singular.php, then index.php
        ("/?s=welcome", "index.php", 200),  # a search: search.php, then index.php
        ("/?cat=1", "index.php", 200),  # a category: category.php, archive.php, then index.php
        ("/?p=999999", "index.php", 404),  # no such post: 404.php, then index.php
    ]


def check_pages(site: Site, ids: dict[str, int], links: dict[str, str]) -> dict[str, object]:
    post = ids["Hello & welcome"]
    requests = requests_of(ids, links)
    theme = {path: page(site, path, template, status) for path, template, status in requests}
    home, home_record = theme["/"]
    single, single_record = theme[f"/?p={post}"]
    # Hand-written fragments. The tagline is stored with esc_html (sanitize_option), and esc_html does not
    # encode its &amp; again; wptexturize turns the title's quotes and & into single character references.
    for fragment in (
        '<a class="skip-link screen-reader-text" href="#content">Skip to content</a>',
        '<p class="site-header__tagline">Notes &amp; essays</p>',
        f'<main id="content" class="site-main"><section class="posts" aria-labelledby="posts-title">',
        f'<a href="http://{HOST}/?p={post}">Hello &#038; welcome</a>',
        f'<a href="http://{HOST}/?p={ids[QUOTED]}">It&#8217;s &#8220;quoted&#8221;</a>',
        "&lt;script&gt;alert(1)&lt;/script&gt; loud</a>",
        "</section></main><footer class=\"site-footer\">",
    ):
        require(fragment in normalized(home), f"the home page lacks {fragment!r}:\n{body_of(home)}")
    require("<script>alert(1)" not in home, "the home page holds the stored <script> element")
    # functions.php turns on title-tag, so wp_head() writes the document title the shell does not write itself.
    require(len(re.findall(r"<title>[^<]+</title>", home)) == 1, "the home page has no document title from title-tag")
    require(home_record["content"] == 0, f"the home page ran the_content {home_record['content']} times")
    for fragment in (
        '<article class="entry"><h1 class="entry__title">Hello &#038; welcome</h1>',
        # WordPress 7.0 renders the paragraph block with its block class.
        '<div class="entry__content"><p class="wp-block-paragraph">First paragraph, with <em>emphasis</em>.</p></div></article></main>',
    ):
        require(fragment in normalized(single), f"the post page lacks {fragment!r}:\n{body_of(single)}")
    require(single_record["content"] == 1, f"the post page ran the_content {single_record['content']} times")
    page_title = f'<h2 class="post-summary__title"><a href="http://{HOST}/?page_id={ids["About"]}">About</a></h2>'
    require(page_title in normalized(theme[f"/?page_id={ids['About']}"][0]), "the page did not render with index.php")
    book = normalized(theme[links["A book"]][0])
    require('<h1 class="entry__title">A book</h1>' in book, f"the book did not render with single.php:\n{body_of(book)}")
    search = normalized(theme["/?s=welcome"][0])
    require(f'<a href="http://{HOST}/?p={post}">Hello &#038; welcome</a>' in search and "loud</a>" not in search, "the search did not list only its match")
    require(f'<a href="http://{HOST}/?p={ids[QUOTED]}">' in normalized(theme["/?cat=1"][0]), "the category did not list its posts")
    missing = normalized(theme["/?p=999999"][0])
    require('<section class="posts" aria-labelledby="posts-title"><h1 id="posts-title" class="posts__title">Latest writing</h1><p class="posts__empty">Nothing here yet.</p></section>' in missing, f"the 404 did not show the empty listing:\n{body_of(missing)}")
    # The same requests with the hand-written twin.
    activated = site.php("activate", TWIN)
    require(activated["stylesheet"] == TWIN and activated["errors"] is None, f"the twin did not activate: {activated!r}")
    for path, template, status in requests:
        twin, twin_record = page(site, path, template, status)
        require(normalized(twin) == normalized(theme[path][0]), f"{path} differs from the hand-written twin:\n{normalized(theme[path][0])}\n{normalized(twin)}")
        require(twin_record["content"] == theme[path][1]["content"], f"{path}: the twin ran the_content {twin_record['content']} times")
    hostile = check_hostile(site, post)
    activate(site)
    loop = check_loop_hooks(site, post)
    return {"pages": len(requests), "hostile": hostile, "loopHooks": loop}


def check_hostile(site: Site, post: int) -> dict[str, str]:
    """With the twin active: esc_url writes a link to another host for these URLs. Then with Quiet Press: every such link
    is empty."""
    twin = {
        "relative": '<a href="//other.test/x">',
        # esc_url deletes the quote, so /"/other.test/x becomes a protocol-relative link.
        "quote": '<a href="//other.test/x">',
        # esc_url keeps a numeric character reference, written as &#047;, which the browser decodes to /.
        "entity": '<a href="/&#047;other.test/x">',
    }
    for value, fragment in twin.items():
        _, _, body = site.get(f"/?p={post}&wphx_link={value}")
        require(f'<p class="entry__date">{fragment}' in normalized(body), f"wphx_link={value}: the twin's esc_url did not write {fragment}")
    activate(site)
    results = {}
    for value in ("js", "relative", "quote", "entity"):
        html, _ = page(site, f"/?p={post}&wphx_link={value}", "single.php")
        require('<p class="entry__date"><a href="">' in normalized(html), f"wphx_link={value} kept a link:\n{normalized(html)}")
        # Core's own <link rel="canonical"> in wp_head() prints the filtered URL too; the theme's markup does not.
        article = normalized(html)[normalized(html).find('<article class="entry">') : normalized(html).find("</article>")]
        require("javascript:" not in article and "other.test" not in article, f"wphx_link={value} wrote the URL into the article")
        results[value] = 'href=""'
    # home_url('/') filtered to a javascript: URL: the header's home link, read through the same check.
    html, _ = page(site, "/?wphx_home=js", "index.php")
    require('<p class="site-header__title"><a href="" rel="home">' in normalized(html), f"wphx_home=js kept the home link:\n{body_of(html)}")
    results["home"] = 'href=""'
    site.php("activate", TWIN)
    return results


def check_loop_hooks(site: Site, post: int) -> dict[str, bool]:
    """Where output that the Loop's hooks print lands: a list template collects the Loop before its markup prints."""
    home, _ = page(site, "/?wphx_loop_start=1", "index.php")
    single, _ = page(site, f"/?p={post}&wphx_loop_start=1", "single.php")
    missing, _ = page(site, "/?p=999999&wphx_loop_start=1", "index.php", 404)
    expected = {
        "home": (home, '<main id="content" class="site-main"><!-- loop_start --><!-- loop_end --><section class="posts"'),
        "post": (single, '<main id="content" class="site-main"><!-- loop_start --><article class="entry">'),
        "postEnd": (single, "</article><!-- loop_end --></main>"),
        "notFound": (missing, '<main id="content" class="site-main"><!-- loop_no_results --><section class="posts"'),
    }
    for name, (html, fragment) in expected.items():
        require(fragment in normalized(html), f"{name}: the loop hooks did not print {fragment!r}:\n{body_of(html)}")
    return {name: True for name in expected}


def run_playwright(site: Site, scratch: Path, post: int) -> dict[str, object]:
    tooling = scratch / "playwright"
    tooling.mkdir()
    shutil.copyfile(SCRIPT_DIRECTORY / "theme-playwright.mjs", tooling / "theme-playwright.mjs")
    result = subprocess.run(
        [
            "docker", "run", "--rm", "--network", f"{site.project}_default", "--ipc=host",
            "--mount", f"type=bind,src={tooling},dst=/work/tooling",
            "--mount", f"type=bind,src={NODE_MODULES},dst=/work/node_modules,readonly",
            "-w", "/work/tooling", PLAYWRIGHT_IMAGE,
            "node", "theme-playwright.mjs", f"http://{HOST}", f"/?p={post}", "/work/tooling/evidence.json",
        ],
        stdout=sys.stderr,
        stderr=sys.stderr,
        check=False,
    )
    require(result.returncode == 0, f"theme-playwright.mjs exited {result.returncode}")
    evidence = json.loads((tooling / "evidence.json").read_text())
    require(evidence.get("outcome") == "passed", f"theme-playwright.mjs failed: {evidence!r}")
    # CI keeps the screenshots for a reviewer to look at (WORDPRESSHX_THEME_SCREENSHOTS); nothing compares them.
    keep = os.environ.get("WORDPRESSHX_THEME_SCREENSHOTS")
    if keep:
        Path(keep).mkdir(parents=True, exist_ok=True)
        for image in tooling.glob("*.png"):
            shutil.copyfile(image, Path(keep) / image.name)
    return evidence


def exercise(site: Site, archive: Path, scratch: Path) -> dict[str, object]:
    installed = site.inner.php("/opt/wordpresshx/install.php")
    require(installed == {"freshInstall": True, "installed": True, "seed": "sdk-090"}, f"unexpected install: {installed!r}")
    site.inner.copy(SCRIPT_DIRECTORY / "theme-wordpress.php", PROBE)
    run([*site.inner.compose, "exec", "--no-TTY", "wordpress-mysql", "mkdir", "-p", "/var/www/html/wp-content/mu-plugins"])
    site.inner.copy(SCRIPT_DIRECTORY / "theme-observer-mu-plugin.php", "/var/www/html/wp-content/mu-plugins/wordpresshx-theme-observer.php")
    site.inner.copy(FIXTURE / "twin" / TWIN, f"/var/www/html/wp-content/themes/{TWIN}")
    require(site.php("serve") == {"home": f"http://{HOST}"}, "the site did not move to its container name")
    extractors = install(site, archive)
    activate(site)
    seeded = site.php("seed")
    ids = {str(title): int(value) for title, value in seeded["ids"].items()}
    links = {str(title): str(value) for title, value in seeded["links"].items()}
    pages = check_pages(site, ids, links)
    accessibility = run_playwright(site, scratch, ids["Hello & welcome"])
    site.php("activate", TWIN)
    deleted = site.php("delete", SLUG)
    require(deleted == {"result": True, "exists": False, "active": TWIN}, f"deleting the theme gave {deleted!r}")
    return {"wordpress": "7.0", "install": extractors, "pages": pages, "accessibility": accessibility["accessibility"], "deleted": True}


def main() -> None:
    if len(sys.argv) != 2:
        raise SystemExit("usage: test-theme.py <compiled-wphx-runtime>")
    shared_runtime = Path(sys.argv[1])
    with tempfile.TemporaryDirectory(prefix="wordpresshx-theme-") as raw:
        scratch = Path(raw)
        runtime_root = plugin_blocks.private_runtime(shared_runtime, scratch)
        cli = ["node", str(runtime_root.resolve() / "index.js")]
        projects = scratch / "projects"
        projects.mkdir()
        project = build(cli, projects)
        built = check_build(cli, project)
        with settings_lane.WordPressSite(f"wordpresshx-theme-{scratch.name[-8:].lower()}") as inner:
            result = exercise(Site(inner), project / "dist" / f"{SLUG}.zip", scratch)
    print(json.dumps({"build": built, **result}, sort_keys=True))


if __name__ == "__main__":
    main()
