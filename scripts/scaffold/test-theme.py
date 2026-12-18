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
   load_template, tink_hxx or component registry);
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
   - a post_link filter that returns `javascript:alert(1)` or the
     protocol-relative `//other.test/x` gives `href=""`, where the
     hand-written twin's esc_url() keeps `//other.test/x`;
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
    run([*cli, "build", "--project", str(project), "--json"])
    require(archive.read_bytes() == first, "a second build gave other ZIP bytes")
    return {"files": len(files), "goldens": len(GOLDENS)}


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


def page(site: Site, path: str, template: str) -> tuple[str, dict[str, object]]:
    status, headers, body = site.get(path)
    require(status == 200, f"{path} answered {status}")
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


def check_pages(site: Site, ids: dict[str, int]) -> dict[str, object]:
    post = ids["Hello & welcome"]
    requests = [("/", "index.php"), (f"/?p={post}", "single.php"), (f"/?page_id={ids['About']}", "index.php")]
    theme = {path: page(site, path, template) for path, template in requests}
    home, home_record = theme["/"]
    single, single_record = theme[f"/?p={post}"]
    about, _ = theme[f"/?page_id={ids['About']}"]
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
    require("<h2 class=\"post-summary__title\"><a href=\"http://" + HOST + f"/?page_id={ids['About']}\">About</a></h2>" in normalized(about), "the page did not render with index.php")
    # The same requests with the hand-written twin.
    activated = site.php("activate", TWIN)
    require(activated["stylesheet"] == TWIN and activated["errors"] is None, f"the twin did not activate: {activated!r}")
    for path, template in requests:
        twin, twin_record = page(site, path, template)
        require(normalized(twin) == normalized(theme[path][0]), f"{path} differs from the hand-written twin:\n{normalized(theme[path][0])}\n{normalized(twin)}")
        require(twin_record["content"] == theme[path][1]["content"], f"{path}: the twin ran the_content {twin_record['content']} times")
    hostile = check_hostile(site, post)
    activate(site)
    loop = check_loop_start(site, post)
    return {"pages": len(requests), "hostile": hostile, "loopStart": loop}


def check_hostile(site: Site, post: int) -> dict[str, str]:
    """With the twin active: esc_url keeps a protocol-relative URL. Then with Quiet Press: both links are empty."""
    _, _, body = site.get(f"/?p={post}&wphx_link=relative")
    require('<p class="entry__date"><a href="//other.test/x">' in normalized(body), "the twin's esc_url did not keep //other.test/x")
    activate(site)
    results = {}
    for value in ("js", "relative"):
        html, _ = page(site, f"/?p={post}&wphx_link={value}", "single.php")
        require('<p class="entry__date"><a href="">' in normalized(html), f"wphx_link={value} kept a link:\n{normalized(html)}")
        # Core's own <link rel="canonical"> in wp_head() prints the filtered URL too; the theme's markup does not.
        article = normalized(html)[normalized(html).find('<article class="entry">') : normalized(html).find("</article>")]
        require("javascript:" not in article and "other.test" not in article, f"wphx_link={value} wrote the URL into the article")
        results[value] = 'href=""'
    site.php("activate", TWIN)
    return results


def check_loop_start(site: Site, post: int) -> dict[str, bool]:
    home, _ = page(site, "/?wphx_loop_start=1", "index.php")
    single, _ = page(site, f"/?p={post}&wphx_loop_start=1", "single.php")
    before_section = '<main id="content" class="site-main"><!-- loop_start --><section class="posts"'
    before_article = '<main id="content" class="site-main"><!-- loop_start --><article class="entry">'
    require(before_section in normalized(home), f"loop_start did not print before the home page's markup:\n{normalized(home)}")
    require(before_article in normalized(single), f"loop_start did not print before the post's markup:\n{normalized(single)}")
    return {"homeBeforeMarkup": True, "postBeforeArticle": True}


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
    pages = check_pages(site, ids)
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
