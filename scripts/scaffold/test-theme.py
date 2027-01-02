#!/usr/bin/env python3
"""A classic WordPress theme written only in Haxe, built by wphx and run in real WordPress 7.0.

The theme, Quiet Press (packages/cli/test/theme/project), declares
`WordPress.theme` with a template for each slot (`Index`, `Single`, `Page`,
`Archive`, `FrontPage`, `Search`, `NotFound`), a header and a footer, and a
hand-written stylesheet. It declares four theme supports and two menu
locations, primary and footer (with the pages as its fallback). Its lists
show their pagination, its posts their classes, featured image, page links
and comments, its header the custom logo and the primary menu, and its footer
and 404 page the footer menu. The compiled wphx CLI given as the first
argument builds it. The script then checks:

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
   - the pinned Theme Check plugin (THEME_CHECK_URL, its SHA-256 checked)
     finds exactly the REQUIRED and WARNING items written below;
   - WordPress holds the menu locations and theme supports written below
     (REGISTERED) for the theme and for the twin;
   - the template hierarchy picks front-page.php for the front page (the
     latest posts, their second page, and a static page), single.php for a
     post (of two post types, and the second page of a post split with
     <!--nextpage-->), page.php for a page, search.php for a search,
     archive.php for a category, its second page and an author, 404.php for a missing post,
     and index.php for the page of posts, each expectation written from the
     hierarchy of WordPress's documentation (the observer mu-plugin reads
     template_include, and returns it unchanged);
   - each page's HTML, with whitespace between tags removed, equals the
     HTML of the same request with Quiet Press Twin, the same theme written
     by hand in PHP (packages/cli/test/theme/twin);
   - fragments written by hand: the reading time that a project class outside
     the markup package computes, a <script> title and a search for markup
     are text, texturized quotes stay single entities, the content's blocks
     are rendered, the skip link and main#content are there, lists show the
     pagination of two posts a page, posts and pages their post_class(),
     the post of two pages its page links, a post its comment and comment
     form, an archive its title, and the_content runs once on a post or page
     page and never on a list, whose records have no `content`;
   - a post_link filter that returns `javascript:alert(1)`, the
     protocol-relative `//other.test/x`, `/"/other.test/x` or
     `/&#47;other.test/x` gives `href=""`, where the hand-written twin's
     esc_url() writes `//other.test/x` for the second and third, and keeps
     the character reference of the last (as `&#047;`), which the browser
     decodes to `/`;
   - every URL that the URL rule admits in test-theme-url-rule.py goes
     through WordPress's own esc_url() into an href, and Chromium resolves
     each to the kind of link written there by hand (a path of the site, a
     fragment, the origin of an http(s) URL, or no link for `https://`, which
     has no host), while six refused URLs, given to the same check
     as admitted, produce three links to another host and three empty links;
   - a loop_start hook that prints writes its output inside main#content
     before the template's markup on the front page, and before the article
     on a post page, and loop_no_results before a search's empty results
     (see "Print order" in the CLI README);
   - with no menu assigned, the primary location writes nothing and the
     footer location the pages; with a menu at the primary location, a custom
     logo and a featured image set, the front page, a post and the 404 page
     show them, the same as the twin;
   - WP_DEBUG reports no notice, warning, deprecation or _doing_it_wrong;
   - the URL of each PHP file in the ZIP, requested as a visitor, answers
     status 200 and an empty page, with PHP set to print every message; in a
     copy of the theme without its ABSPATH lines, exactly the files written
     below (GUARDED_FILES) answer something else, and a file that causes only
     a deprecation shows its message;
   - `wp i18n make-pot` (the pinned WP-CLI image, as the plugin checks run it)
     finds exactly the messages and translators: comments written below
     (THEME_MESSAGES) in the theme's text domain;
   - with a hand-written Slovenian translation of the theme in
     wp-content/languages/themes/ and an empty Slovenian core translation
     (packages/cli/test/theme/languages, .l10n.php files), and the site
     language set to Slovenian, the theme's name and description, the skip
     link, the menu labels, the template texts written with `tr` and the
     comment count are Slovenian on the front page, a post, a search and the
     404 page; the count of three comments takes Slovenian's third plural
     form; a translation's <b> and & are text; each page equals the twin's;
     and no page reports a translation loaded too early, which the observer
     records when the test causes one on purpose;
   - in Chromium (the pinned Playwright image), axe-core finds no serious or
     critical WCAG 2 A/AA violation on the home page and a post, at 1280 and
     390 pixels, the skip link takes the first Tab, nothing overflows
     sideways and the landmarks are in order (theme-playwright.mjs);
   - deleting the theme as Appearance > Themes does removes its folder.
3. Quiet Press with its single.php kept in hand-written PHP
   (`Templates.external(Single, "assets/templates/single.php")`, the twin's
   single.php with one marker comment, packages/cli/test/theme/external):
   - the build copies the file as it is to single.php, in the folder and
     the ZIP, keeps comments.php and the comment-reply script for it, lists
     the copy as a copy of the author's file in the generated-file record
     (and `wphx inspect --why`), with no PHP quality validator, and keeps it
     out of the PHP quality gate's files; a plan that a project macro
     rewrote to copy another file, or to fill a generated slot, is refused
     with nothing written;
   - the ZIP replaces the installed theme as the upload screen's "Replace
     installed with uploaded" does; the hierarchy picks the copied
     single.php for every post request, whose HTML is the twin's with the
     marker, and every other page still equals the twin's; of the PHP files'
     URLs, only that of the author's single.php does not answer an empty page;
   - an edit of the file builds into the copy and is not touched by the
     build, a syntax error in it stops the build with WPHX3400 and writes
     nothing, and `wphx clean` removes the copy and keeps the file;
   - a theme whose only template, Index, is hand-written builds without a
     markup package into the files written below, and an empty or a
     Latin-1 hand-written file stops the build with nothing written.
4. The commands of docs/themes.md, run as they are written
   with this wphx as `wphx` (`wphx new theme`, `wphx build`, `npm test`):
   the new theme installs, activates with the header values written below,
   and the hierarchy picks its index.php, single.php and page.php with
   hand-written fragments and no notice; the URL of each PHP file answers
   an empty page; Theme Check finds the REQUIRED and WARNING items written
   above, and axe-core the same as for Quiet Press.
5. A plugin with the theme's slug and a class of the same Haxe name with other
   functions (packages/cli/test/theme/companion), neither naming a PHP
   namespace: with both active, the front page is the one without the plugin,
   and a comment has the plugin's markup (wordpresshx-fg9p).
6. A theme whose slug, media, is the handle of a stylesheet of WordPress's own
   (LOUD): its front page loads its own style.css and css/theme.css
   (wordpresshx-ixso). The same theme calls toUpperCase, and without mbstring
   it answers with the reason.

Every expected value is written by hand from the theme's source, WordPress
7.0 behavior, and the twin.
"""

from __future__ import annotations

import hashlib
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
plugin_production = import_module("test-plugin-production")
settings_lane = import_module("test-plugin-settings")
url_rule = import_module("test-theme-url-rule")
# WP-CLI's i18n commands, as the plugin translation checks run them.
sys.path.append(str(SCRIPT_DIRECTORY.parent / "examples"))
wp_i18n = import_module("wp_i18n")

ROOT = Path(__file__).resolve().parents[2]
FIXTURE = ROOT / "packages/cli/test/theme"
SLUG = "quiet-press"
TWIN = "quiet-press-twin"
HOST = "wordpress-mysql"
PROBE = "/opt/wordpresshx/theme-wordpress.php"
PLAYWRIGHT_IMAGE = "mcr.microsoft.com/playwright@sha256:6446946a1d9fd62d9ae501312a2d76a43ee688542b21622056a372959b65d63d"
NODE_MODULES = ROOT / "packages/gutenberg/build-tooling/node_modules"
# The Theme Check plugin of WordPress.org's theme review, pinned by version and by the SHA-256 of its ZIP. WordPress.org
# builds plugin ZIPs on request; should it ever rebuild this one, the SHA-256 check fails loudly, and the same version
# is in the plugin's SVN at https://plugins.svn.wordpress.org/theme-check/tags/20260901/.
THEME_CHECK_VERSION = "20260901"
THEME_CHECK_URL = f"https://downloads.wordpress.org/plugin/theme-check.{THEME_CHECK_VERSION}.zip"
THEME_CHECK_SHA256 = "41681c1d4d878cc7f487b6f38c8866df0243897bd51deab1ba38f0afa2738042"
# Theme Check's REQUIRED items that the generated theme still has, written by hand from its report; the README
# lists them as limits. The first two are what the WordPress.org directory asks of a submitted theme; the third is
# wphx's `Update URI: false`, which keeps WordPress from offering a directory theme of the same slug as an update.
THEME_CHECK_REQUIRED = [
    "Could not find the file readme.txt in the theme.",
    "No screenshot detected! Please include a screenshot.png or screenshot.jpg.",
    "Update URI: is found from your style.css header. This feature is only for themes that are distributed outside the theme directory. Remove from your style.css file.",
]
# Its one WARNING, written from the plugin's checks/class-copyright-notice-check.php.
THEME_CHECK_WARNINGS = [
    "Could not find a copyright notice for the theme. A copyright notice is needed if your theme is licenced as GPL. Learn how to add a copyright notice (opens in a new window).",
]
# What WordPress registered for both themes on after_setup_theme, written from functions.php of each.
REGISTERED = {
    "menus": {"primary": "Primary menu", "footer-menu": "Footer menu"},
    "supports": {
        "title-tag": True,
        "automatic-feed-links": True,
        "custom-logo": True,
        "post-thumbnails": True,
        "wp-block-styles": True,
        "responsive-embeds": True,
        "custom-header": False,
        "custom-background": False,
    },
    "html5": ["comment-form", "comment-list", "search-form", "gallery", "caption", "navigation-widgets"],
}

# The theme folder, written by hand: the native files wphx generates, one
# template per slot and comments.php, the reflaxe.php classes of the ten
# markup classes (nine functions that a template names and one helper) and of
# Reading, which markup calls, and reflaxe.php's class for Int arithmetic.
MARKUP = "includes/markup/modules/5_quiet/5_press/6_markup"
THEME_FILES = [
    "404.php",
    "archive.php",
    "comments.php",
    "css/theme.css",
    "footer.php",
    "front-page.php",
    "functions.php",
    "header.php",
    "includes/TemplateLocals.php",
    "includes/autoload.php",
    f"{MARKUP}/10_SearchView/10_SearchView.php",
    f"{MARKUP}/10_SiteFooter/10_SiteFooter.php",
    f"{MARKUP}/10_SiteHeader/10_SiteHeader.php",
    f"{MARKUP}/11_ArchiveView/11_ArchiveView.php",
    f"{MARKUP}/11_MissingView/11_MissingView.php",
    f"{MARKUP}/7_Article/7_Article.php",
    f"{MARKUP}/7_Listing/7_Listing.php",
    f"{MARKUP}/8_PageView/8_PageView.php",
    f"{MARKUP}/9_FrontView/9_FrontView.php",
    f"{MARKUP}/9_Summaries/9_Summaries.php",
    "includes/markup/modules/5_quiet/5_press/7_Reading/7_Reading.php",
    "includes/markup/runtime/ReflaxePhpInt32Runtime.php",
    "index.php",
    "page.php",
    "search.php",
    "single.php",
    "style.css",
    "third-party-licenses.txt",
]
GOLDENS = [
    "style.css",
    "functions.php",
    "header.php",
    "footer.php",
    "index.php",
    "single.php",
    "page.php",
    "archive.php",
    "front-page.php",
    "search.php",
    "404.php",
    "comments.php",
    "includes/TemplateLocals.php",
    "includes/autoload.php",
]
# The files that call WordPress as soon as PHP runs them, so each needs the line below to end quietly when a visitor
# requests its URL. The others in THEME_FILES only declare a class, or load the files that do.
GUARDED_FILES = [
    "404.php",
    "archive.php",
    "comments.php",
    "footer.php",
    "front-page.php",
    "functions.php",
    "header.php",
    "index.php",
    "page.php",
    "search.php",
    "single.php",
]
GUARD = b"defined( 'ABSPATH' ) || exit;\n"
DISPATCH = re.compile(
    r"template_include|template_redirect|locate_template|load_template|tink[._/]hxx|hxx[._/]_internal|coconut|virtual.?dom|component.?registry|template.?resolver",
    re.IGNORECASE,
)
# Quiet Press with single.php kept as hand-written PHP: where the project keeps the file, and the one line it adds to the
# twin's single.php (packages/cli/test/theme/external/single.php).
EXTERNAL_SOURCE = "assets/templates/single.php"
EXTERNAL_MARKER = "<!-- single.php of Quiet Press, written by hand in PHP -->"
# The PHP files of the theme folder that the full PHP quality gate checks: every one but the hand-written copy.
GATED_PHP = len([name for name in THEME_FILES if name.endswith(".php")]) - 1

# The theme that the commands of docs/themes.md make, written by hand from the scaffold.
README_SLUG = "quiet-notes"
LOUD = "media"  # also the handle of a stylesheet that WordPress registers itself
README_MARKUP = "includes/markup/modules/5_quiet/5_notes/6_markup"
README_THEME_FILES = [
    "comments.php",
    "css/theme.css",
    "footer.php",
    "functions.php",
    "header.php",
    "includes/TemplateLocals.php",
    "includes/autoload.php",
    f"{README_MARKUP}/10_SiteFooter/10_SiteFooter.php",
    f"{README_MARKUP}/10_SiteHeader/10_SiteHeader.php",
    f"{README_MARKUP}/7_Article/7_Article.php",
    f"{README_MARKUP}/7_Listing/7_Listing.php",
    f"{README_MARKUP}/8_PageView/8_PageView.php",
    "index.php",
    "page.php",
    "single.php",
    "style.css",
    "third-party-licenses.txt",
]

# URLs that the URL rule refuses, given to check_url_rule as if it admitted them as paths of the site, with the kind of
# link that the check must report for each: esc_url keeps the first and the character reference of the third (which the
# browser decodes to /), and deletes the quote of the second, so each goes to other.test.
# For the last three WordPress writes an empty href, which loses the intended destination.
WRONGLY_ADMITTED = {
    b"//other.test/x": "http://other.test",
    b'/"/other.test/x': "http://other.test",
    b"/&#47;other.test/x": "http://other.test",
    b"#a:b": "empty",
    b"?at=10:30": "empty",
    b"index.php?at=10:30": "empty",
}
# Translations (check_messages and check_translations). Every message of the theme's text domain that `wp i18n make-pot`
# must find in the built theme, as (msgctxt, msgid, msgid_plural), written by hand: the skip link of header.php, the
# menu descriptions of functions.php and TemplateLocals.php, the comment count and "Comments are closed." of
# comments.php, and each `tr` text of the markup package (FrontView, Listing, SearchView, Summaries, MissingView and
# SiteFooter). The theme's name and description, which make-pot reads from style.css's header, have no line in code.
THEME_MESSAGES = {
    (None, "Skip to content", None),
    (None, "Primary menu", None),
    (None, "Footer menu", None),
    (None, "%s comment", "%s comments"),
    (None, "Comments are closed.", None),
    (None, "Latest writing", None),
    (None, "All writing", None),
    (None, "Results for %1$s", None),
    (None, "Nothing here yet.", None),
    (None, "No. %1$d, %2$s", None),
    (None, "Nothing here", None),
    (None, "There is nothing at this address on %1$s.", None),
    (None, "Go to the front page", None),
    (None, "%1$s is written in Haxe with WordPressHx.", None),
}
# The translators: comments make-pot finds, by msgid; every other message has none. comments.php writes the first; for
# a text with values, `tr` writes each placeholder and the last field name of its value.
TRANSLATORS_COMMENTS = {
    "%s comment": ["translators: %s: the number of comments."],
    "Results for %1$s": ["translators: %1$s: searchQuery"],
    "No. %1$d, %2$s": ["translators: 1: id, 2: date"],
    "There is nothing at this address on %1$s.": ["translators: %1$s: name"],
    "%1$s is written in Haxe with WordPressHx.": ["translators: %1$s: name"],
}
# The theme's Slovenian translation and an empty Slovenian core translation, written by hand in WordPress's PHP
# translation format (.l10n.php), which WordPress 7.0 prefers to a .mo file of the same name. Slovenian has four plural
# forms and chooses the third for 3, where the English rule chooses the second.
LANGUAGES = FIXTURE / "languages"
LOCALE = "sl_SI"
LANGUAGE_DIRECTORY = "/var/www/html/wp-content/languages"
HEADER = {"name": "Quiet Press", "description": "A quiet reading theme, written in Haxe."}
TRANSLATED_HEADER = {"name": "Tihi tisk", "description": "Tiha tema za branje, napisana v Haxe."}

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
    # Hand-written: the projects whose code is in the theme besides the author's own.
    plugin_production.assert_license_file(folder, "Quiet Press", {
        "Haxe, standard library": ("MIT", "The MIT License\n\nCopyright (C)2005-2016 Haxe Foundation\n"),
        "WordPressHx": ("GPL-2.0-or-later", "GNU GENERAL PUBLIC LICENSE\n                       Version 2, June 1991\n"),
    })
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
    ('"kind":"posts","menus":[],"parameter":"posts"', '"kind":"post","menus":[],"parameter":"posts"', "theme index template takes post, which its place does not give"),
    # A field the reader has no template tag for.
    ('"fields":["date","id","link","postClass","title"]', '"fields":["date","id","link","postClass","secret","title"]', "theme plan field is not a value a template can read"),
    # The search query read in an archive's record of the request.
    ('"fields":["archiveTitle","pagination"]', '"fields":["archiveTitle","pagination","searchQuery"]', "theme archive template request record field searchQuery is not a value it can read, or is out of order"),
    # A record of the request for the footer, which takes the site only. (The plan's keys are sorted, and only the
    # footer's record reads the site's name alone.)
    (
        '{"fields":["name"],"kind":"site","menus":["footer-menu"],"parameter":"site"},"methodName":"render","request":null',
        '{"fields":["name"],"kind":"site","menus":["footer-menu"],"parameter":"site"},"methodName":"render","request":{"fields":["pagination"],"kind":"request","menus":[],"parameter":"request"}',
        "theme footer takes a record of the request, which its place does not give",
    ),
    # A record of the request for single.php, which shows one post.
    (
        '"pageLinks","postClass","thumbnail","title"],"kind":"post","menus":[],"parameter":"post"},"methodName":"render","request":null,"sourcePath":"src/quiet/press/markup/Article.hx"',
        '"pageLinks","postClass","thumbnail","title"],"kind":"post","menus":[],"parameter":"post"},"methodName":"render","request":{"fields":["pagination"],"kind":"request","menus":[],"parameter":"request"},"sourcePath":"src/quiet/press/markup/Article.hx"',
        "theme single template takes a record of the request, which its place does not give",
    ),
    # Both parameters of index.php's function under one name, which PHP would not accept.
    ('"kind":"request","menus":[],"parameter":"request"', '"kind":"request","menus":[],"parameter":"posts"', "theme index template takes two parameters of one name"),
    # The featured image read without the support that gives it.
    ('"supports":["custom-logo","post-thumbnails","wp-block-styles","responsive-embeds"]', '"supports":["custom-logo","wp-block-styles","responsive-embeds"]', "theme single template record field thumbnail needs the theme support post-thumbnails, which the plan does not list"),
    # A menu location that no record reads any more.
    ('"kind":"site","menus":["footer-menu"]', '"kind":"site","menus":[]', "theme menu location footer-menu is read by no header, footer or 404 record"),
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
            require(result.returncode == 5, f"a plan rewritten to {replacement!r} built ({result.returncode}):\n{result.stdout}")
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
            linked = linked.replace("{site.footerMenu}<p>", f"{{site.footerMenu}}<a href={{{link}}}>{{site.name}}</a><p>")
            require(linked.count(link) == 1, f"the footer fixture no longer has the text that {link} replaces")
            footer.write_text(linked, encoding="utf-8")
            result = subprocess.run([*cli, "build", "--project", str(project), "--json"], text=True, capture_output=True, check=False)
            require(result.returncode == 5, f"a footer with {link} built ({result.returncode}):\n{result.stdout}")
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

    def php(self, *arguments: str, options: tuple[str, ...] = ()) -> dict[str, object]:
        """One mode of the probe, run as www-data, the web server's user, as the Appearance screens run."""
        result = run([*self.inner.compose, "exec", "--no-TTY", "--user", "www-data", "wordpress-mysql", "php", "-d", "display_errors=1", *options, PROBE, *arguments])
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
    """Each request with the template WordPress 7.0's hierarchy picks for it in Quiet Press, and its status, written
    from the Template Hierarchy page of the WordPress developer documentation, with the latest posts on the front page.
    Quiet Press has front-page.php, single.php, page.php, archive.php, search.php, 404.php and index.php."""
    hello, two, about = ids["Hello & welcome"], ids["Two pages"], ids["About"]
    return [
        ("/", "front-page.php", 200),  # the front page: front-page.php, whatever show_on_front says
        ("/?paged=2", "front-page.php", 200),  # its second page is the front page too (is_front_page)
        (f"/?p={hello}", "single.php", 200),  # a post: single-post-<slug>.php, single-post.php, then single.php
        (f"/?p={two}", "single.php", 200),
        (f"/?p={two}&page=2", "single.php", 200),  # the second page of a post split with <!--nextpage-->
        (links["A book"], "single.php", 200),  # a post of the post type wphx_book: single-wphx_book.php, then single.php
        (f"/?page_id={about}", "page.php", 200),  # a page: its page template, page-<slug>.php, page-<id>.php, page.php
        ("/?s=welcome", "search.php", 200),  # a search: search.php
        ("/?s=%3Cb%3Ewelcome", "search.php", 200),  # a search for markup, which finds nothing
        ("/?cat=1", "archive.php", 200),  # a category: category-<slug>.php, category-<id>.php, category.php, archive.php
        ("/?cat=1&paged=2", "archive.php", 200),  # its second page is the same archive
        ("/?author=1", "archive.php", 200),  # an author: author-<nicename>.php, author-<id>.php, author.php, archive.php
        ("/?p=999999", "404.php", 404),  # no such post: 404.php
    ]


def static_front_requests(ids: dict[str, int]) -> list[tuple[str, str, int]]:
    """With the page About on the front page and the latest posts on the page Blog (Settings > Reading)."""
    return [
        ("/", "front-page.php", 200),  # a static front page: front-page.php comes before its page templates
        (f"/?page_id={ids['Blog']}", "index.php", 200),  # the page of posts: home.php, then index.php
    ]


def compare_with_twin(site: Site, requests: list[tuple[str, str, int]], theme: dict[str, tuple[str, dict[str, object]]]) -> None:
    """The same requests with the hand-written twin give the same HTML and run the_content as often."""
    activated = site.php("activate", TWIN)
    require(activated["stylesheet"] == TWIN and activated["errors"] is None, f"the twin did not activate: {activated!r}")
    for path, template, status in requests:
        twin, twin_record = page(site, path, template, status)
        ours, theirs = normalized(theme[path][0]), normalized(twin)
        if ours != theirs:
            at = next((index for index, (left, right) in enumerate(zip(ours, theirs)) if left != right), min(len(ours), len(theirs)))
            require(False, f"{path} differs from the hand-written twin at character {at}:\ntheme: {ours[max(0, at - 300) : at + 300]}\ntwin:  {theirs[max(0, at - 300) : at + 300]}")
        require(twin_record["content"] == theme[path][1]["content"], f"{path}: the twin ran the_content {twin_record['content']} times")
    activate(site)


def contains(html: str, fragments: tuple[str, ...], what: str) -> None:
    for fragment in fragments:
        require(fragment in normalized(html), f"{what} lacks {fragment!r}:\n{body_of(html)}")


def direct_php_requests(site: Site, archive: Path, folder: str) -> list[str]:
    """The theme's PHP files whose URL answers a visitor anything but status 200 and an empty page.

    Every file below wp-content/themes has a URL, and PHP runs it there without WordPress. A file that calls a WordPress
    function then ends in a fatal error: an error page, a line in PHP's log and, on a server that displays errors, the
    file's path. `archive` is the theme's ZIP, which names the files; `folder` is the theme's folder on the site, where
    show_php_messages() makes a message part of the page.
    """
    with zipfile.ZipFile(archive) as opened:
        names = [name.partition("/")[2] for name in opened.namelist() if name.endswith(".php")]
    require("functions.php" in names and "includes/TemplateLocals.php" in names, f"the ZIP holds the PHP files {names!r}")
    answers = {name: site.get(f"/wp-content/themes/{folder}/{name}") for name in names}
    return [name for name, (status, _, body) in answers.items() if (status, body) != (200, "")]


def show_php_messages(site: Site, scratch: Path) -> None:
    """PHP prints every message, down to a deprecation, into the answer of a theme file requested by its URL. WordPress's
    own pages run from the site's root, which this .htaccess does not cover."""
    settings = scratch / "themes.htaccess"
    settings.write_text("php_flag display_errors on\nphp_value error_reporting -1\n", encoding="ascii")
    site.inner.copy(settings, "/var/www/html/wp-content/themes/.htaccess")


def check_direct_requests(site: Site, archive: Path, scratch: Path) -> dict[str, int]:
    """Each PHP file of Quiet Press ends quietly when a visitor requests its URL; without its ABSPATH line, each file of
    GUARDED_FILES does not, and a file that only causes a deprecation shows it. This runs before any page of the theme:
    opcache keeps a file that it compiled before show_php_messages(), without the messages of that compilation."""
    show_php_messages(site, scratch)
    loud = direct_php_requests(site, archive, SLUG)
    require(loud == [], f"PHP files of the theme did not answer their URL with an empty page: {loud!r}")
    unguarded = f"{SLUG}-unguarded"
    copy = scratch / unguarded
    with zipfile.ZipFile(archive) as opened:
        for name in opened.namelist():
            target = copy / name.partition("/")[2]
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(opened.read(name).replace(GUARD, b""))
    # A deprecation leaves the status at 200, so only its text in the page shows it.
    (copy / "deprecation.php").write_text("<?php trigger_error( 'visible to the check', E_USER_DEPRECATED );\n", encoding="ascii")
    installed = f"/var/www/html/wp-content/themes/{unguarded}"
    site.inner.copy(copy, installed)
    loud = direct_php_requests(site, archive, unguarded)
    require(loud == GUARDED_FILES, f"without their ABSPATH lines, the files that did not answer an empty page are {loud!r}, not {GUARDED_FILES!r}")
    status, _, body = site.get(f"/wp-content/themes/{unguarded}/deprecation.php")
    require(status == 200 and "visible to the check" in body, f"PHP's messages are not in the answers: a deprecation gave {status} {body!r}")
    run([*site.inner.compose, "exec", "--no-TTY", "wordpress-mysql", "rm", "-rf", installed])
    return {"files": len([name for name in THEME_FILES if name.endswith(".php")]), "unguardedReported": len(loud)}


def check_pages(site: Site, ids: dict[str, int], links: dict[str, str]) -> dict[str, object]:
    hello, two, about, quoted = ids["Hello & welcome"], ids["Two pages"], ids["About"], ids[QUOTED]
    requests = requests_of(ids, links)
    theme = {path: page(site, path, template, status) for path, template, status in requests}
    html = {path: value[0] for path, value in theme.items()}
    content = {path: value[1]["content"] for path, value in theme.items()}
    # Hand-written fragments. The tagline is stored with esc_html (sanitize_option), and esc_html does not encode
    # its &amp; again; wptexturize turns the titles' quotes and & into single character references. Two posts a page:
    # the front page lists the newest two, Two pages and the <script> title, and its second page the other two.
    home = html["/"]
    contains(home, (
        '<a class="skip-link screen-reader-text" href="#content">Skip to content</a>',
        '<p class="site-header__tagline">Notes &amp; essays</p>',
        '<main id="content" class="site-main"><section class="posts" aria-labelledby="posts-title"><h1 id="posts-title" class="posts__title">Latest writing</h1><div class="posts__items">',
        f'<article class="post-summary post-{two} post type-post status-publish format-standard hentry category-uncategorized">',
        f'<a href="http://{HOST}/?p={two}">Two pages</a>',
        "&lt;script&gt;alert(1)&lt;/script&gt; loud</a>",
        # Reading.note, a project class outside the markup package: it loops over the posts, 3 minutes for
        # each of the two and one more, and writes a star for each minute.
        '<p class="posts__reading">2 posts, 7 minutes to read *******</p>',
        '<nav class="navigation pagination"',
        f'href="http://{HOST}/?paged=2"',
        "</section></main><footer class=\"site-footer\">",
    ), "the front page")
    require("<script>alert(1)" not in home, "the front page holds the stored <script> element")
    # No menu is assigned yet: the primary location writes nothing, and the footer's writes its fallback, the pages.
    header = normalized(home)[normalized(home).find('<header class="site-header">') : normalized(home).find("</header>")]
    require("<nav" not in header and "custom-logo" not in header, f"the header shows a menu or a logo before any is set:\n{header}")
    # The pages in a nav labelled as the location's menu would be: wp_page_menu() alone writes a nav without a label.
    contains(home, (f'<footer class="site-footer"><nav aria-label="Footer menu"><ul class="menu"><li class="page_item page-item-{about}"><a href="http://{HOST}/?page_id={about}">About</a></li>',), "the footer's page list")
    require(f"?p={hello}" not in home, "the front page lists a post of its second page")
    # functions.php turns on title-tag, so wp_head() writes the document title the shell does not write itself.
    require(len(re.findall(r"<title>[^<]+</title>", home)) == 1, "the front page has no document title from title-tag")
    contains(html["/?paged=2"], (
        f'<a href="http://{HOST}/?p={hello}">Hello &#038; welcome</a>',
        f'<a href="http://{HOST}/?p={quoted}">It&#8217;s &#8220;quoted&#8221;</a>',
        f'href="http://{HOST}/"',
    ), "the front page's second page")
    contains(html[f"/?p={hello}"], (
        f'<article class="entry post-{hello} post type-post status-publish format-standard hentry category-uncategorized"><h1 class="entry__title">Hello &#038; welcome</h1>',
        # WordPress 7.0 renders the paragraph block with its block class.
        '<div class="entry__content"><p class="wp-block-paragraph">First paragraph, with <em>emphasis</em>.</p>',
        '</figure></div><section id="comments" class="comments-area"><h2 class="comments-title">3 comments</h2><ol class="comment-list">',
        "<p>A first comment.</p>",
        "<p>A third comment.</p>",
        # Threaded comments: functions.php enqueues the script that moves the form under the comment replied to.
        "/wp-includes/js/comment-reply.min.js",
        f'<form action="http://{HOST}/wp-comments-post.php" method="post" id="commentform" class="comment-form">',
        "</section></article></main>",
    ), "the post page")
    require("post-nav-links" not in html[f"/?p={hello}"], "a post of one page has page links")
    # The post's content is read before its comments, as a hand-written theme prints it, so its image is among the
    # first that WordPress loads without loading="lazy", ahead of the three comments' avatars.
    image = re.search(r'<img[^>]*w-logo-blue\.png[^>]*>', html[f"/?p={hello}"])
    require(image is not None and 'loading="lazy"' not in image.group(0), f"the post's first image is lazy-loaded: {image.group(0) if image else None!r}")
    contains(html[f"/?p={two}"], ("<p class=\"wp-block-paragraph\">Page one.</p></div><p class=\"post-nav-links\">", f"?p={two}&#038;page=2"), "the first page of Two pages")
    require("Page two." not in html[f"/?p={two}"], "the first page of Two pages shows its second page")
    # Two pages takes no comments and has none: no comments section, no comment form, no reply script.
    require('id="comments"' not in html[f"/?p={two}"] and "comment-reply" not in html[f"/?p={two}"], "a post closed to comments shows a comments section")
    contains(html[f"/?p={two}&page=2"], ("<p class=\"wp-block-paragraph\">Page two.</p></div><p class=\"post-nav-links\">",), "the second page of Two pages")
    require("Page one." not in html[f"/?p={two}&page=2"], "the second page of Two pages shows its first page")
    contains(html[links["A book"]], ('<h1 class="entry__title">A book</h1>',), "the book")
    contains(html[f"/?page_id={about}"], (
        f'<article class="page-entry post-{about} page type-page status-publish hentry"><h1 class="page-entry__title">About</h1>',
        '<div class="page-entry__content"><p class="wp-block-paragraph">A page, which this theme shows with page.php.</p></div></article>',
    ), "the page")
    search = html["/?s=welcome"]
    contains(search, ('<h1 id="posts-title" class="posts__title">Results for welcome</h1>', f'<a href="http://{HOST}/?p={hello}">Hello &#038; welcome</a>', '<p class="posts__reading">One post, 4 minutes to read ****</p>'), "the search")
    require("loud</a>" not in search and "navigation pagination" not in search, "the search did not list only its one match")
    contains(html["/?s=%3Cb%3Ewelcome"], (
        '<h1 id="posts-title" class="posts__title">Results for &lt;b&gt;welcome</h1><div class="posts__items"><p class="posts__empty">Nothing here yet.</p></div></section>',
    ), "the search for markup")
    contains(html["/?cat=1"], ('<h1 id="posts-title" class="posts__title">Category: <span>Uncategorized</span></h1>', f'href="http://{HOST}/?paged=2&#038;cat=1"'), "the category")
    contains(html["/?cat=1&paged=2"], (
        '<h1 id="posts-title" class="posts__title">Category: <span>Uncategorized</span></h1>',
        f'<a href="http://{HOST}/?p={hello}">Hello &#038; welcome</a>',
        f'href="http://{HOST}/?cat=1"',
    ), "the category's second page")
    require(f"?p={two}" not in html["/?cat=1&paged=2"], "the category's second page lists a post of its first page")
    contains(html["/?author=1"], ('<h1 id="posts-title" class="posts__title">Author: <span>',), "the author archive")
    contains(html["/?p=999999"], (
        '<main id="content" class="site-main"><section class="missing" aria-labelledby="missing-title"><h1 id="missing-title" class="missing__title">Nothing here</h1>',
        f'<a href="http://{HOST}/">Go to the front page</a>',
    ), "the 404 page")
    # the_content runs only for a template whose record reads content: once on a post or page page, never on a list.
    expected_content = {path: (1 if template in ("single.php", "page.php") else 0) for path, template, _ in requests}
    require(content == expected_content, f"the_content ran {content!r} times, expected {expected_content!r}")
    compare_with_twin(site, requests, theme)
    # A static front page (About) and a page of posts (Blog).
    fronted = site.php("front", "page", str(about), str(ids["Blog"]))
    require(fronted == {"showOnFront": "page", "pageOnFront": about, "pageForPosts": ids["Blog"]}, f"the static front page gave {fronted!r}")
    statics = static_front_requests(ids)
    static = {path: page(site, path, template, status) for path, template, status in statics}
    front = static["/"][0]
    contains(front, (
        f'<h1 id="posts-title" class="posts__title">Latest writing</h1><div class="posts__items"><article class="post-summary post-{about} page type-page status-publish hentry"><h2 class="post-summary__title"><a href="http://{HOST}/">About</a></h2>',
    ), "the static front page")
    require("navigation pagination" not in front and f"?p={hello}" not in front, "the static front page lists posts")
    contains(static[f"/?page_id={ids['Blog']}"][0], (
        '<h1 id="posts-title" class="posts__title">All writing</h1>',
        f'<a href="http://{HOST}/?p={two}">Two pages</a>',
        '<nav class="navigation pagination"',
    ), "the page of posts")
    compare_with_twin(site, statics, static)
    restored = site.php("front", "posts")
    require(restored["showOnFront"] == "posts", f"the front page did not go back to the latest posts: {restored!r}")
    site.php("activate", TWIN)
    hostile = check_hostile(site, hello)
    activate(site)
    loop = check_loop_hooks(site, hello)
    decorated = check_decorated(site, ids)
    return {"pages": len(requests) + len(statics) + decorated, "hostile": hostile, "loopHooks": loop}


def check_decorated(site: Site, ids: dict[str, int]) -> int:
    """A menu at the primary location, a custom logo and a featured image, each rendered as the twin renders them;
    the footer location, which has no menu, still shows its fallback, the list of pages."""
    hello, about = ids["Hello & welcome"], ids["About"]
    decorated = site.php("decorate", str(hello), str(about))
    require(decorated["items"] == 3, f"the menu was not written: {decorated!r}")
    requests = [("/", "front-page.php", 200), (f"/?p={hello}", "single.php", 200), ("/?p=999999", "404.php", 404)]
    theme = {path: page(site, path, template, status) for path, template, status in requests}
    home = normalized(theme["/"][0])
    contains(home, (
        # get_custom_logo(): the logo, linked to the front page, with the site's name as its text.
        f'<header class="site-header"><a href="http://{HOST}/" class="custom-logo-link" rel="home" aria-current="page"><img',
        'class="custom-logo"',
        # wp_nav_menu() in a nav labelled with the location's description, the menu's three items in order.
        '<nav class="menu-main-container" aria-label="Primary menu"><ul id="menu-main" class="menu">',
        f'<a href="http://{HOST}/" aria-current="page">Front page</a>',
        f'<a href="http://{HOST}/?page_id={about}">About</a>',
        f'<a href="http://{HOST}/?p={hello}">Hello &#038; welcome</a></li></ul></nav></header>',
    ), "the decorated front page")
    contains(theme[f"/?p={hello}"][0], ('wp-post-image',), "the post with a featured image")
    require(home.find('class="custom-logo"') < home.find("site-header__title"), "the logo is not before the site's name")
    compare_with_twin(site, requests, theme)
    return len(requests)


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
        # Core's own <link rel="canonical"> in wp_head(), and core's comment HTML (each comment's permalink), print the
        # filtered URL too, through esc_url alone, as in a hand-written theme; the theme's own markup does not.
        article = normalized(html)[normalized(html).find('<article class="entry ') : normalized(html).find('<section id="comments"')]
        require("javascript:" not in article and "other.test" not in article, f"wphx_link={value} wrote the URL into the article")
        results[value] = 'href=""'
    # home_url('/') filtered to a javascript: URL: the header's home link, read through the same check.
    html, _ = page(site, "/?wphx_home=js", "front-page.php")
    require('<p class="site-header__title"><a href="" rel="home">' in normalized(html), f"wphx_home=js kept the home link:\n{body_of(html)}")
    results["home"] = 'href=""'
    site.php("activate", TWIN)
    return results


def check_loop_hooks(site: Site, post: int) -> dict[str, bool]:
    """Where output that the Loop's hooks print lands: a list template collects the Loop before its markup prints."""
    home, _ = page(site, "/?wphx_loop_start=1", "front-page.php")
    single, _ = page(site, f"/?p={post}&wphx_loop_start=1", "single.php")
    nothing, _ = page(site, "/?s=%3Cb%3Ewelcome&wphx_loop_start=1", "search.php")
    expected = {
        "home": (home, '<main id="content" class="site-main"><!-- loop_start --><!-- loop_end --><section class="posts"'),
        "post": (single, '<main id="content" class="site-main"><!-- loop_start --><article class="entry '),
        "postEnd": (single, "</article><!-- loop_end --></main>"),
        "noResults": (nothing, '<main id="content" class="site-main"><!-- loop_no_results --><section class="posts"'),
    }
    for name, (html, fragment) in expected.items():
        require(fragment in normalized(html), f"{name}: the loop hooks did not print {fragment!r}:\n{body_of(html)}")
    return {name: True for name in expected}


def playwright(site: Site, tooling: Path, script: str, *arguments: str) -> dict[str, object]:
    """Runs one of this folder's Playwright scripts in the pinned image, on the site's network, and gives its evidence."""
    tooling.mkdir()
    for source in (SCRIPT_DIRECTORY / script, ROOT / "scripts/testing/accessibility.mjs"):
        shutil.copyfile(source, tooling / source.name)
    result = subprocess.run(
        [
            "docker", "run", "--rm", "--network", f"{site.project}_default", "--ipc=host",
            "--mount", f"type=bind,src={tooling},dst=/work/tooling",
            "--mount", f"type=bind,src={NODE_MODULES},dst=/work/node_modules,readonly",
            "-w", "/work/tooling", PLAYWRIGHT_IMAGE,
            "node", script, *arguments, "/work/tooling/evidence.json",
        ],
        stdout=sys.stderr,
        stderr=sys.stderr,
        check=False,
    )
    require(result.returncode == 0, f"{script} exited {result.returncode}")
    evidence = json.loads((tooling / "evidence.json").read_text())
    require(evidence.get("outcome") == "passed", f"{script} failed: {evidence!r}")
    return evidence


def check_url_rule(site: Site, scratch: Path) -> dict[str, int]:
    """Each URL that the URL rule admits, written by WordPress's own esc_url into an href and resolved by Chromium, is
    the kind of link written by hand in test-theme-url-rule.py; the check reports the URLs of WRONGLY_ADMITTED."""
    admitted = [(url.encode("utf-8"), kind) for url, kind in url_rule.CASES if kind] + [(url, kind) for url, kind in url_rule.BYTE_CASES if kind]
    admitted += [(url.encode("utf-8"), kind) for _, url, kind in url_rule.TRIMMED]
    cases = admitted + [(url, url_rule.PATH) for url in WRONGLY_ADMITTED]
    urls = scratch / "admitted-urls.hex"
    urls.write_text("".join("u" + url.hex() + "\n" for url, _ in cases), encoding="ascii")
    site.inner.copy(urls, "/tmp/admitted-urls.hex")
    written = [bytes.fromhex(value) for value in site.php("escurl", "/tmp/admitted-urls.hex")["written"]]
    links = scratch / "admitted-urls.html"
    links.write_bytes(b'<!doctype html><meta charset="utf-8"><title>Links</title>\n' + b"".join(b'<a href="' + href + b'">link</a>\n' for href in written))
    site.inner.copy(links, "/var/www/html/admitted-urls.html")
    kinds = playwright(site, scratch / "url-rule-playwright", "theme-url-rule-playwright.mjs", f"http://{HOST}/admitted-urls.html")["kinds"]
    require(len(written) == len(kinds) == len(cases), f"{len(cases)} URLs gave {len(written)} hrefs and {len(kinds)} links")
    # A list, not a dict: a URL of WRONGLY_ADMITTED that the corpus admits too is reported twice.
    reported = [(url, kind) for (url, expected), kind in zip(cases, kinds) if kind != expected]
    wanted = list(WRONGLY_ADMITTED.items())
    require(reported == wanted, f"links of another kind than written by hand: {reported!r}, expected only {wanted!r}")
    return {"admitted": len(admitted), "wronglyAdmittedReported": len(reported)}


def run_playwright(site: Site, scratch: Path, post: int, name: str = "playwright", prefix: str = "") -> dict[str, object]:
    tooling = scratch / name
    evidence = playwright(site, tooling, "theme-playwright.mjs", f"http://{HOST}", f"/?p={post}")
    # CI keeps the screenshots for a reviewer to look at (WORDPRESSHX_THEME_SCREENSHOTS); nothing compares them.
    keep = os.environ.get("WORDPRESSHX_THEME_SCREENSHOTS")
    if keep:
        Path(keep).mkdir(parents=True, exist_ok=True)
        for image in tooling.glob("*.png"):
            shutil.copyfile(image, Path(keep) / (prefix + image.name))
    return evidence


def check_messages(archive: Path, scratch: Path) -> dict[str, object]:
    """WP-CLI's `wp i18n make-pot`, run on the built theme as the plugin checks run it, finds exactly the hand-written
    messages in the theme's text domain, with the hand-written translators: comments and no warning about a missing
    one, and the Slovenian translation has a translation for each of them and for the theme's name and description."""
    work = scratch / "messages"
    with zipfile.ZipFile(archive) as opened:
        opened.extractall(work)
    entries, warnings_text, _ = wp_i18n.make_pot(work, SLUG)
    found = set(entries)
    require(
        found == THEME_MESSAGES,
        f"make-pot found other messages:\n  missing {sorted(THEME_MESSAGES - found, key=str)}\n  extra {sorted(found - THEME_MESSAGES, key=str)}",
    )
    comments = {message[1]: comment for message, comment in entries.items() if comment}
    require(comments == TRANSLATORS_COMMENTS, f"make-pot found the translators: comments {comments!r}")
    warnings = [line for line in warnings_text.splitlines() if "translators:" in line]
    require(warnings == [], f"make-pot warned about translators: comments:\n{warnings_text}")
    keys = run(["php", "-r", "echo json_encode(array_keys((include $argv[1])['messages']));", str(LANGUAGES / f"{SLUG}-{LOCALE}.l10n.php")])
    translated = set(json.loads(keys.stdout))
    expected = {message[1] for message in THEME_MESSAGES} | set(HEADER.values())
    require(translated == expected, f"the Slovenian translation translates {sorted(translated)}, not {sorted(expected)}")
    return {"messages": len(found), "translatorsComments": len(comments)}


def check_translations(site: Site, ids: dict[str, int]) -> dict[str, object]:
    """Quiet Press in Slovenian. With the theme's translation where WordPress.org language packs put a theme's
    (wp-content/languages/themes/) and the site language set to Slovenian, WordPress loads it just in time, with no
    load_theme_textdomain() in the theme: the theme's name and description, the generated skip link, menu labels and
    comment count, and the `tr` texts of the markup are Slovenian, a translation's <b> and & are text, and each page
    equals the hand-written twin's, which uses the same text domain. No page reports a translation loaded too early,
    and the observer does record one that it causes on purpose."""
    hello = ids["Hello & welcome"]
    english = site.php("header", SLUG)
    require(english == {"locale": "en_US", **HEADER}, f"the English header is {english!r}")
    run([*site.inner.compose, "exec", "--no-TTY", "wordpress-mysql", "mkdir", "-p", f"{LANGUAGE_DIRECTORY}/themes"])
    core = f"{LANGUAGE_DIRECTORY}/{LOCALE}.l10n.php"
    theme_file = f"{LANGUAGE_DIRECTORY}/themes/{SLUG}-{LOCALE}.l10n.php"
    site.inner.copy(LANGUAGES / f"{LOCALE}.l10n.php", core)
    site.inner.copy(LANGUAGES / f"{SLUG}-{LOCALE}.l10n.php", theme_file)
    try:
        language = site.php("language", LOCALE)
        require(language == {"WPLANG": LOCALE}, f"setting the site language gave {language!r}")
        header = site.php("header", SLUG)
        require(header == {"locale": LOCALE, **TRANSLATED_HEADER}, f"the Slovenian header is {header!r}")
        requests = [("/", "front-page.php", 200), (f"/?p={hello}", "single.php", 200), ("/?s=%3Cb%3Ewelcome", "search.php", 200), ("/?p=999999", "404.php", 404)]
        # page() requires that no page reports a notice, among them _load_textdomain_just_in_time's "triggered too early".
        theme = {path: page(site, path, template, status) for path, template, status in requests}
        html = {path: value[0] for path, value in theme.items()}
        contains(html["/"], (
            '<a class="skip-link screen-reader-text" href="#content">Preskoči na vsebino</a>',
            '<nav class="menu-main-container" aria-label="Glavni meni">',
            # The translation's <b> and & are text: server HXX escapes what tr gives.
            '<h1 id="posts-title" class="posts__title">Najnovejši &lt;b&gt;zapisi&lt;/b&gt; &amp; beležke</h1>',
            f'<p class="post-summary__meta">Št. {ids["Two pages"]}, ',
            '<footer class="site-footer"><nav aria-label="Meni v nogi">',
            " je napisana v Haxe z WordPressHx.</p></footer>",
        ), "the Slovenian front page")
        require("<b>zapisi" not in html["/"], "a translation's <b> reached the front page as markup")
        # 3 takes Slovenian's third form; the English rule would give the second, "3 komentarja".
        contains(html[f"/?p={hello}"], ('<h2 class="comments-title">3 komentarji</h2>',), "the Slovenian post page")
        contains(html["/?s=%3Cb%3Ewelcome"], (
            '<h1 id="posts-title" class="posts__title">Zadetki za &lt;b&gt;welcome</h1><div class="posts__items"><p class="posts__empty">Tu še ni ničesar.</p></div>',
        ), "the Slovenian search page")
        contains(html["/?p=999999"], (
            '<h1 id="missing-title" class="missing__title">Tu ni ničesar</h1>',
            f' ni ničesar. <a href="http://{HOST}/">Na prvo stran</a></p>',
        ), "the Slovenian 404 page")
        compare_with_twin(site, requests, theme)
        # The observer's own too-early __() call for the theme's domain shows that it records the report.
        answered, _, body = site.get("/?wphx_translate_early=1")
        _, record = observed(body)
        require(
            answered == 200 and any(notice.startswith("doing_it_wrong_run: _load_textdomain_just_in_time") for notice in record["notices"]),
            f"the observer did not record a translation loaded too early: {answered} {record['notices']!r}",
        )
    finally:
        site.php("language", "default")
        run([*site.inner.compose, "exec", "--no-TTY", "wordpress-mysql", "rm", "-f", core, theme_file])
    return {"locale": LOCALE, "pages": len(requests), "header": True, "tooEarlyControl": True}


def theme_check_plugin(scratch: Path) -> Path:
    """The pinned Theme Check plugin, downloaded through scripts/ci/fetch.sh, checked against its SHA-256 and unpacked
    into a folder of its own."""
    folder = scratch / "theme-check"
    folder.mkdir()
    archive = folder / "theme-check.zip"
    run(["bash", str(ROOT / "scripts/ci/fetch.sh"), "curl", "--fail", "--silent", "--show-error", "--location", "--output", str(archive), THEME_CHECK_URL])
    digest = hashlib.sha256(archive.read_bytes()).hexdigest()
    require(digest == THEME_CHECK_SHA256, f"the Theme Check ZIP has SHA-256 {digest}, not the pinned {THEME_CHECK_SHA256}")
    unpacked = folder / "unpacked"
    unpacked.mkdir()
    with zipfile.ZipFile(archive) as opened:
        for name in opened.namelist():
            require(name.startswith("theme-check/") and ".." not in Path(name).parts, f"the Theme Check ZIP holds {name!r}")
        opened.extractall(unpacked)
    return unpacked / "theme-check"


def check_theme_check(site: Site, scratch: Path) -> dict[str, object]:
    """Theme Check's REQUIRED items for the installed theme are exactly the ones written above."""
    site.inner.copy(theme_check_plugin(scratch), "/var/www/html/wp-content/plugins/theme-check")
    report = site.php("themecheck", SLUG)
    required = sorted(str(item["value"]) for item in report["messages"] if item["type"] == "REQUIRED")
    require(required == sorted(THEME_CHECK_REQUIRED), "Theme Check's REQUIRED items differ:\n" + "\n".join(required))
    warnings = sorted(str(item["value"]) for item in report["messages"] if item["type"] == "WARNING")
    require(warnings == sorted(THEME_CHECK_WARNINGS), "Theme Check's WARNING items differ:\n" + "\n".join(warnings))
    counts: dict[str, int] = {}
    for item in report["messages"]:
        counts[str(item["type"])] = counts.get(str(item["type"]), 0) + 1
    # The RECOMMENDED items are printed for the log, not compared.
    recommended = sorted(str(item["value"])[:120] for item in report["messages"] if item["type"] == "RECOMMENDED")
    return {"version": THEME_CHECK_VERSION, "passed": report["success"], "required": len(required), "warnings": len(warnings), "messages": dict(sorted(counts.items())), "recommended": recommended}


def check_registered(site: Site) -> dict[str, bool]:
    """The menu locations and theme supports that WordPress holds for each theme, which rendering alone does not show:
    wp_nav_menu() reads a location's menu, and get_custom_logo() and get_the_post_thumbnail() their images, whether
    or not the theme registered them."""
    results = {}
    for stylesheet in (TWIN, SLUG):
        if stylesheet == SLUG:
            activate(site)
        else:
            require(site.php("activate", TWIN)["errors"] is None, "the twin did not activate")
        registered = site.php("registered")
        require(registered == {"stylesheet": stylesheet, **REGISTERED}, f"{stylesheet} registered {registered!r}")
        results[stylesheet] = True
    return results


def build_external(cli: list[str], project: Path) -> dict[str, object]:
    """Quiet Press with single.php kept as hand-written PHP: the build copies the file as it is, and records the copy as
    the author's."""
    site_source = project / "src/quiet/press/Site.hx"
    declaration = site_source.read_text(encoding="utf-8")
    generated = "Templates.of(Single, Article.render)"
    require(declaration.count(generated) == 1, "the theme fixture no longer declares Single with Article.render")
    source = project / EXTERNAL_SOURCE
    source.parent.mkdir(parents=True)
    shutil.copyfile(FIXTURE / "external/single.php", source)
    site_source.write_text(declaration.replace(generated, f'Templates.external(Single, "{EXTERNAL_SOURCE}")'), encoding="utf-8")
    events = [json.loads(line) for line in run([*cli, "build", "--project", str(project), "--json"]).stdout.splitlines()]
    require(any(event.get("event") == "build-published" for event in events), "the theme with an external single.php published nothing")
    folder = project / "build/wordpress" / SLUG
    files = sorted(str(path.relative_to(folder)) for path in folder.rglob("*") if path.is_file())
    # The same files: single.php is now the copy, and Article.render stays a markup class that nothing calls.
    require(files == THEME_FILES, f"the theme folder with an external single.php holds {files!r}")
    written = source.read_bytes()
    require((folder / "single.php").read_bytes() == written, "single.php is not the hand-written file as it is")
    with zipfile.ZipFile(project / "dist" / f"{SLUG}.zip") as opened:
        require(opened.read(f"{SLUG}/single.php") == written, "the ZIP's single.php is not the hand-written file")
    # A hand-written single.php may call comments_template(): comments.php and the comment-reply script stay.
    for name in ("functions.php", "comments.php"):
        require((folder / name).read_bytes() == (FIXTURE / "expected" / name).read_bytes(), f"{name} differs from its golden with an external single.php")
    manifest = json.loads((project / "build/wordpress/_GeneratedFiles.json").read_text(encoding="utf-8"))
    entries = {entry["path"]: entry for entry in manifest["files"]}
    copy = entries[f"build/wordpress/{SLUG}/single.php"]
    require(copy["kind"] == "wordpress.theme.author-file-copy.template-single", f"the copy is recorded as {copy['kind']!r}")
    # The PHP quality gate did not check the copy, so the record names no PHP quality validator for it.
    require(copy["validatorIds"] == ["wphx.deterministic-archive", "wphx.plugin-public-php"], f"the copy names the validators {copy['validatorIds']!r}")
    spans = [(span["path"], span["sourceSha256"], span["symbol"]) for span in copy["sourceSpans"]]
    require(spans == [(EXTERNAL_SOURCE, hashlib.sha256(written).hexdigest(), "Templates.external")], f"the copy's source is {spans!r}")
    require(all(path.startswith(("build/", "dist/", ".wphx/")) for path in entries), "the generated-file record names a file outside the output")
    why = [json.loads(line) for line in run([*cli, "inspect", "--why", f"build/wordpress/{SLUG}/single.php", "--project", str(project), "--json"]).stdout.splitlines()]
    artifact = next(line["artifact"] for line in why if "artifact" in line)
    require(artifact["sourceSpans"][0]["path"] == EXTERNAL_SOURCE, f"inspect --why names {artifact['sourceSpans']!r}")
    quality = json.loads((project / "build/wordpress/.wphx/php-quality.json").read_text(encoding="utf-8"))
    lanes = {entry["path"]: entry["lane"] for entry in quality["files"]}
    require(lanes["single.php"] == "theme-external", f"the PHP quality report gives single.php the lane {lanes['single.php']!r}")
    require(quality["checks"]["phpFileCount"] == GATED_PHP, f"the PHP quality gate checked {quality['checks']['phpFileCount']} PHP files, not {GATED_PHP}")
    return {"files": len(files), "phpGated": GATED_PHP, "tamperedPlans": reject_tampered_externals(cli, project)}


# (the plan's hand-written template entry rewritten, the WPHX3301 problem): a project macro that points the copy at
# another file, or at a slot that a generated template fills, stops the build before anything is written.
EXTERNAL_ENTRY = '{"path":"assets/templates/single.php","slot":"single"}'
EXTERNAL_TAMPERING = (
    # A source in the build's own output, outside the asset roots.
    ('{"path":"build/wordpress/quiet-press/functions.php","slot":"single"}', "theme single external template is not the path of a .php file in an asset root"),
    ('{"path":"assets/../src/quiet/press/Site.php","slot":"single"}', "theme single external template is not the path of a .php file in an asset root"),
    ('{"path":"assets/theme.css","slot":"single"}', "theme single external template is not the path of a .php file in an asset root"),
    ('{"path":"assets/templates/none.php","slot":"single"}', "theme single external template assets/templates/none.php is not a regular file of the project"),
    # index.php is a generated template of Quiet Press.
    ('{"path":"assets/templates/single.php","slot":"index"}', "theme plan fills the slot index twice"),
)


def reject_tampered_externals(cli: list[str], project: Path) -> int:
    """The theme plan reader checks the hand-written template entries of a plan that a project macro rewrote."""
    site = project / "src/quiet/press/Site.hx"
    tamper = project / "src/quiet/press/Tamper.hx"
    good = site.read_text(encoding="utf-8")
    before = snapshot(project)
    tamper.write_text(TAMPER_MACRO, encoding="utf-8")
    try:
        for replacement, problem in EXTERNAL_TAMPERING:
            site.write_text(good.replace("final class Site {", f"@:build(quiet.press.Tamper.install('{EXTERNAL_ENTRY}', '{replacement}'))\nfinal class Site {{"), encoding="utf-8")
            result = subprocess.run([*cli, "build", "--project", str(project), "--json"], text=True, capture_output=True, check=False)
            require(result.returncode == 5, f"a plan rewritten to {replacement!r} built ({result.returncode}):\n{result.stdout}")
            diagnostics = [json.loads(line)["payload"]["diagnostic"] for line in result.stdout.splitlines() if json.loads(line).get("event") == "diagnostic"]
            require([(item["code"], item["problem"]) for item in diagnostics] == [("WPHX3301", problem)], f"a plan rewritten to {replacement!r} gave {diagnostics!r}")
            require(snapshot(project) == before, f"a plan rewritten to {replacement!r} changed the build")
    finally:
        tamper.unlink()
        site.write_text(good, encoding="utf-8")
    return len(EXTERNAL_TAMPERING)


# A theme whose one template is hand-written: no markup package, no header or footer markup.
HAND_MADE = "hand-made"
HAND_MADE_SITE = """package hand.made;

import wordpresshx.WordPress;

/** A theme whose one template is hand-written PHP. */
final class Site {
\tpublic static final definition = WordPress.theme({templates: [Templates.external(Index, "assets/templates/index.php")]});
}
"""
HAND_MADE_INDEX = b"""<?php
get_header();
?>
<main id="content" class="site-main">
<?php
while ( have_posts() ) :
\tthe_post();
\tthe_title( '<h2>', '</h2>' );
endwhile;
?>
</main>
<?php
get_footer();
"""
# Its theme folder, written by hand: the shell, setup, comments.php and licence texts that wphx writes, and the copy.
HAND_MADE_FILES = [
    "comments.php",
    "footer.php",
    "functions.php",
    "header.php",
    "includes/autoload.php",
    "index.php",
    "style.css",
    "third-party-licenses.txt",
]


def check_hand_made(cli: list[str], parent: Path) -> dict[str, object]:
    """A theme whose only template, Index, is hand-written builds without a markup package. A hand-written file that is
    empty or not UTF-8 stops the build before anything is written."""
    run([*cli, "new", "theme", HAND_MADE, "--project", str(parent), "--json"])
    project = parent / HAND_MADE
    shutil.rmtree(project / "src/hand/made/markup")
    (project / "src/hand/made/Site.hx").write_text(HAND_MADE_SITE, encoding="utf-8")
    source = project / "assets/templates/index.php"
    source.parent.mkdir(parents=True)
    source.write_bytes(HAND_MADE_INDEX)
    events = [json.loads(line) for line in run([*cli, "build", "--project", str(project), "--json"]).stdout.splitlines()]
    require(any(event.get("event") == "build-published" for event in events), "the theme of one hand-written template published nothing")
    folder = project / "build/wordpress" / HAND_MADE
    files = sorted(str(path.relative_to(folder)) for path in folder.rglob("*") if path.is_file())
    require(files == HAND_MADE_FILES, f"the theme of one hand-written template holds {files!r}")
    require((folder / "index.php").read_bytes() == HAND_MADE_INDEX, "index.php is not the hand-written file as it is")
    before = snapshot(project)
    for written, problem in (
        (b"", "external template assets/templates/index.php is empty"),
        (b"<?php\n// \xe9t\xe9\n", "external template assets/templates/index.php is not UTF-8 text"),
    ):
        source.write_bytes(written)
        result = subprocess.run([*cli, "build", "--project", str(project), "--json"], text=True, capture_output=True, check=False)
        require(result.returncode == 5, f"a hand-written index.php of {written!r} built ({result.returncode}):\n{result.stdout}")
        diagnostics = [json.loads(line)["payload"]["diagnostic"] for line in result.stdout.splitlines() if json.loads(line).get("event") == "diagnostic"]
        require([(item["code"], item["problem"]) for item in diagnostics] == [("WPHX3301", problem)], f"a hand-written index.php of {written!r} gave {diagnostics!r}")
        require(snapshot(project) == before, f"a hand-written index.php of {written!r} changed the build")
    return {"files": len(files), "refused": 2}


def check_external(site: Site, project: Path, ids: dict[str, int], links: dict[str, str]) -> dict[str, object]:
    """The theme with single.php kept in PHP replaces the installed Quiet Press. The hierarchy picks the copy for every
    post, which renders as written (the twin's single.php and its marker), and every other page still equals the
    twin's."""
    site.inner.copy(project / "dist" / f"{SLUG}.zip", f"/tmp/{SLUG}-external.zip")
    installed = site.php("install", f"/tmp/{SLUG}-external.zip", "ziparchive", "replace")
    require(
        installed == {"result": True, "error": None, "stylesheet": SLUG, "files": THEME_FILES, "outputBytes": 0},
        f"replacing Quiet Press with its external single.php gave {installed!r}",
    )
    activate(site)
    requests = requests_of(ids, links)
    theme: dict[str, tuple[str, dict[str, object]]] = {}
    singles = 0
    for path, template, status in requests:
        html, record = page(site, path, template, status)
        if template == "single.php":
            require(html.count(EXTERNAL_MARKER) == 1, f"{path} did not render the hand-written single.php:\n{body_of(html)}")
            html = html.replace(EXTERNAL_MARKER, "")
            singles += 1
        else:
            require(EXTERNAL_MARKER not in html, f"{path} ({template}) holds the marker of the hand-written single.php")
        theme[path] = (html, record)
    compare_with_twin(site, requests, theme)
    # wphx does not add the ABSPATH line to the author's file, whose first line calls get_header().
    loud = direct_php_requests(site, project / "dist" / f"{SLUG}.zip", SLUG)
    require(loud == ["single.php"], f"with an external single.php, the files that did not answer an empty page are {loud!r}")
    return {"pages": len(requests), "handWritten": singles}


def check_external_source(cli: list[str], project: Path) -> dict[str, bool]:
    """The hand-written file stays the author's: the build copies an edit and never writes the file, refuses PHP that
    does not parse, and `wphx clean` keeps it."""
    source = project / EXTERNAL_SOURCE
    copy = project / "build/wordpress" / SLUG / "single.php"
    edited = source.read_bytes() + b"// Edited by hand.\n"
    source.write_bytes(edited)
    run([*cli, "build", "--project", str(project), "--json"])
    require(source.read_bytes() == edited, "the build changed the hand-written single.php")
    require(copy.read_bytes() == edited, "the build did not copy the edited single.php")
    before = snapshot(project)
    source.write_bytes(b"<?php\nget_header(\n")
    result = subprocess.run([*cli, "build", "--project", str(project), "--json"], text=True, capture_output=True, check=False)
    require(result.returncode == 5, f"a hand-written single.php that does not parse built ({result.returncode}):\n{result.stdout}")
    diagnostics = [json.loads(line)["payload"]["diagnostic"] for line in result.stdout.splitlines() if json.loads(line).get("event") == "diagnostic"]
    require(
        [item["code"] for item in diagnostics] == ["WPHX3400"]
        and diagnostics[0]["problem"].startswith(f"php -l found an error in the hand-written template {EXTERNAL_SOURCE} (single.php): ")
        and diagnostics[0]["source"]["path"] == EXTERNAL_SOURCE,
        f"a hand-written single.php that does not parse gave {diagnostics!r}",
    )
    require(snapshot(project) == before, "a hand-written single.php that does not parse changed the build")
    source.write_bytes(edited)
    run([*cli, "clean", "--project", str(project), "--json"])
    require(not copy.exists(), "wphx clean kept the copy of the hand-written single.php")
    require(source.read_bytes() == edited, "wphx clean changed the hand-written single.php")
    return {"editCopied": True, "syntaxErrorRefused": True, "cleanKeepsSource": True}


def readme_commands() -> str:
    """The commands of docs/themes.md: its first bash block, as written."""
    lines = (ROOT / "docs/themes.md").read_text(encoding="utf-8").splitlines()
    start = lines.index("```bash")
    end = lines.index("```", start + 1)
    return "\n".join(lines[start + 1 : end]) + "\n"


def check_readme_theme(site: Site, cli: list[str], scratch: Path, ids: dict[str, int]) -> dict[str, object]:
    """The commands of docs/themes.md, run as written with this wphx on PATH, make a theme that installs, activates and
    renders its templates in WordPress 7.0."""
    commands = readme_commands()
    require(re.match(rf"wphx new theme {README_SLUG}\b", commands) is not None, f"the commands of docs/themes.md start with {commands.splitlines()[0]!r}")
    tools = scratch / "readme-bin"
    tools.mkdir()
    (tools / "wphx").write_text(f'#!/usr/bin/env bash\nexec {cli[0]} "{cli[1]}" "$@"\n', encoding="utf-8")
    (tools / "wphx").chmod(0o755)
    folder = scratch / "readme-theme"
    folder.mkdir()
    environment = {**os.environ, "PATH": f"{tools}{os.pathsep}{os.environ['PATH']}"}
    result = subprocess.run(["bash", "-euo", "pipefail", "-c", commands], cwd=folder, env=environment, text=True, capture_output=True, check=False)
    require(result.returncode == 0, f"the commands of docs/themes.md failed ({result.returncode}):\n{result.stdout}\n{result.stderr}")
    # npm test runs wphx test: the scaffold's one test passes.
    require("✓ quiet.notes.SiteTest.targetIsTyped" in result.stdout and "1 passed, 0 failed" in result.stdout, f"npm test printed:\n{result.stdout}")
    archive = folder / README_SLUG / "dist" / f"{README_SLUG}.zip"
    require(archive.is_file(), "the commands of docs/themes.md wrote no theme ZIP")
    site.inner.copy(archive, f"/tmp/{README_SLUG}.zip")
    installed = site.php("install", f"/tmp/{README_SLUG}.zip", "ziparchive")
    require(
        installed == {"result": True, "error": None, "stylesheet": README_SLUG, "files": README_THEME_FILES, "outputBytes": 0},
        f"installing the theme of docs/themes.md gave {installed!r}",
    )
    loud = direct_php_requests(site, archive, README_SLUG)
    require(loud == [], f"PHP files of the theme of docs/themes.md did not answer their URL with an empty page: {loud!r}")
    activated = site.php("activate", README_SLUG)
    require(
        activated
        == {
            "stylesheet": README_SLUG,
            "template": README_SLUG,
            "errors": None,
            "outputBytes": 0,
            "name": "Quiet Notes",
            "description": "Quiet Notes theme generated by WordPressHx.",
            "version": "0.0.0",
            "author": "WordPressHx project",
            "textDomain": README_SLUG,
            "requiresWP": "7.0",
            "requiresPHP": "7.4",
            "updateUri": "false",
        },
        f"activating the theme of docs/themes.md gave {activated!r}",
    )
    hello, two, about = ids["Hello & welcome"], ids["Two pages"], ids["About"]
    # The scaffold fills Index, Single and Page: WordPress's hierarchy falls back to index.php for the rest.
    home = normalized(page(site, "/", "index.php")[0])
    contains(home, (
        '<a class="skip-link screen-reader-text" href="#content">Skip to content</a><header class="site-header"><p class="site-header__title"><a href="http://wordpress-mysql/" rel="home">',
        f'<main id="content" class="site-main"><section class="posts"><article class="post-summary post-{two} post type-post status-publish format-standard hentry category-uncategorized"><h2 class="post-summary__title"><a href="http://{HOST}/?p={two}">Two pages</a></h2>',
        '<nav class="navigation pagination"',
        '</section></main><footer class="site-footer"><p>',
    ), "that theme's front page")
    # Its menu location has Quiet Press's name, primary, so switching themes kept the menu "Main" there, as WordPress maps
    # the locations of the theme it leaves (_wp_menus_changed): the header shows it, in a nav labelled as the location.
    contains(home, (
        '</a></p><nav class="menu-main-container" aria-label="Primary menu"><ul id="menu-main" class="menu">',
        f'<a href="http://{HOST}/?page_id={about}">About</a>',
    ), "that theme's header")
    contains(page(site, f"/?p={hello}", "single.php")[0], (
        f'<article class="entry post-{hello} post type-post status-publish format-standard hentry category-uncategorized"><h1 class="entry__title">Hello &#038; welcome</h1>',
        '<section id="comments" class="comments-area"><h2 class="comments-title">3 comments</h2>',
    ), "that theme's post")
    contains(page(site, f"/?page_id={about}", "page.php")[0], (
        f'<article class="page-entry post-{about} page type-page status-publish hentry"><h1 class="page-entry__title">About</h1><div class="page-entry__content"><p class="wp-block-paragraph">A page, which this theme shows with page.php.</p></div></article>',
    ), "that theme's page")
    contains(page(site, "/?p=999999", "index.php", 404)[0], ('<section class="posts"><p>Nothing here yet.</p></section>',), "that theme's 404 page")
    report = site.php("themecheck", README_SLUG)
    required = sorted(str(item["value"]) for item in report["messages"] if item["type"] == "REQUIRED")
    require(required == sorted(THEME_CHECK_REQUIRED), "Theme Check's REQUIRED items for the theme of docs/themes.md differ:\n" + "\n".join(required))
    warnings = sorted(str(item["value"]) for item in report["messages"] if item["type"] == "WARNING")
    require(warnings == sorted(THEME_CHECK_WARNINGS), "Theme Check's WARNING items for the theme of docs/themes.md differ:\n" + "\n".join(warnings))
    accessibility = run_playwright(site, scratch, hello, "readme-playwright", "readme-")
    activate(site)
    deleted = site.php("delete", README_SLUG)
    require(deleted == {"result": True, "exists": False, "active": SLUG}, f"deleting the theme of docs/themes.md gave {deleted!r}")
    return {"commands": len([line for line in commands.splitlines() if line.strip()]), "pages": 4, "themeCheckRequired": len(required), "browser": accessibility["pages"]}


def check_mbstring(site: Site, cli: list[str], scratch: Path) -> dict[str, object]:
    """A theme whose markup calls toUpperCase runs with mbstring. Without it, a page answers with the reason, an
    administrator reads it, and the theme stays active with its menus. Its slug is a handle of WordPress's own styles,
    and its style.css loads all the same (wordpresshx-ixso)."""
    # Exercise an explicit slug in an existing folder before installing this ZIP in WordPress.
    project = scratch / "loud-theme"
    project.mkdir()
    run([*cli, "init", "theme", LOUD, "--project", str(project), "--json"])
    footer = project / "src/media/markup/SiteFooter.hx"
    source = footer.read_text(encoding="utf-8")
    require(source.count("<p>{site.name}</p>") == 1, "the scaffolded footer changed")
    footer.write_text(source.replace("<p>{site.name}</p>", "<p>{site.name.toUpperCase()}</p>"), encoding="utf-8")
    run([*cli, "build", "--project", str(project), "--json"])
    functions = (project / "build/wordpress" / LOUD / "functions.php").read_text(encoding="utf-8")
    # Another plugin's polyfill may define the function without the constant.
    condition = "if ( ! function_exists( 'mb_convert_case' ) || ! defined( 'MB_CASE_UPPER_SIMPLE' ) ) {"
    require(functions.count(condition) == 1, f"{LOUD}'s functions.php does not check for mbstring:\n{functions}")
    site.inner.copy(project / "dist" / f"{LOUD}.zip", f"/tmp/{LOUD}.zip")
    require(site.php("install", f"/tmp/{LOUD}.zip", "ziparchive")["result"] is True, f"{LOUD} did not install")
    message = "Media (media) cannot run: it needs the PHP mbstring extension."
    without = ("-d", "disable_functions=mb_convert_case")
    site.php("activate", LOUD)
    status, _, body = site.get("/")
    require(status == 200 and "<p>WORDPRESSHX SDK HARNESS</p>" in body, f"{LOUD} with mbstring answered {status}:\n{body[-800:]}")
    # Under its bare slug the theme's style.css would not load: WordPress has a stylesheet of the handle "media", and
    # ignores a second registration of a handle.
    sheets = re.findall(r"<link rel='stylesheet' id='([^']+)' href='([^'?]+)", body)
    own = [sheet for sheet in sheets if f"/themes/{LOUD}/" in sheet[1]]
    folder_url = f"http://{HOST}/wp-content/themes/{LOUD}"
    require(
        own == [(f"wphx-{LOUD}-base-css", f"{folder_url}/style.css"), (f"wphx-{LOUD}-theme-css", f"{folder_url}/css/theme.css")],
        f"the stylesheets of {LOUD}'s front page are {sheets!r}",
    )
    refused = site.php("requirement", options=without)
    notices = refused.pop("notices")
    require(isinstance(notices, str) and notices.count(message) == 1, f"the admin notices without mbstring are {notices!r}")
    require(refused == {"stylesheet": LOUD, "menus": ["primary"], "stopped": message, "status": 503}, f"{LOUD} without mbstring gave {refused!r}")
    kept = site.php("requirement")
    require(kept == {"stylesheet": LOUD, "menus": ["primary"], "notices": "", "stopped": None, "status": None}, f"{LOUD} with mbstring gave {kept!r}")
    site.php("activate", SLUG)
    require(site.php("delete", LOUD)["result"] is True, f"{LOUD} was not deleted")
    return {"status": 503, "menusKept": True}


def check_companion(site: Site, cli: list[str], scratch: Path, post: int) -> dict[str, object]:
    """A plugin and a theme of one slug run their own classes. Both have the Haxe class quiet.press.Reading, each with
    functions that the other lacks. With one PHP namespace the plugin's class, which loads first, served the theme too,
    and the front page stopped with "Call to undefined method"."""
    parent = scratch / "companion"
    parent.mkdir()
    run([*cli, "new", "plugin", SLUG, "--project", str(parent), "--json"])
    companion = parent / SLUG
    shutil.copytree(FIXTURE / "companion", companion, dirs_exist_ok=True)
    run([*cli, "build", "--project", str(companion), "--json"])
    before = normalized(page(site, "/", "front-page.php")[0])
    # The line that the theme's own Reading writes.
    contains(before, ('<p class="posts__reading">',), "the front page without the companion plugin")
    site.inner.copy(companion / "build/wordpress" / SLUG, f"/var/www/html/wp-content/plugins/{SLUG}")
    activated = site.php("plugin", f"{SLUG}/{SLUG}.php")
    require(activated == {"error": None, "active": True}, f"activating the companion plugin gave {activated!r}")
    status, _, body = site.get("/")
    require(status == 200, f"the front page with a plugin of the theme's slug answered {status}:\n{body[-1500:]}")
    require(normalized(page(site, "/", "front-page.php")[0]) == before, "a plugin of the theme's slug changed the theme's front page")
    contains(page(site, f"/?p={post}", "single.php")[0], (
        '<p><span class="remark" title="3 words">A first comment.</span></p>',
    ), "a post with the companion plugin")
    return {"frontPageUnchanged": True}


def exercise(site: Site, archive: Path, scratch: Path, cli: list[str], project: Path) -> dict[str, object]:
    installed = site.inner.php("/opt/wordpresshx/install.php")
    require(installed == {"freshInstall": True, "installed": True, "seed": "sdk-090"}, f"unexpected install: {installed!r}")
    site.inner.copy(SCRIPT_DIRECTORY / "theme-wordpress.php", PROBE)
    run([*site.inner.compose, "exec", "--no-TTY", "wordpress-mysql", "mkdir", "-p", "/var/www/html/wp-content/mu-plugins"])
    site.inner.copy(SCRIPT_DIRECTORY / "theme-observer-mu-plugin.php", "/var/www/html/wp-content/mu-plugins/wordpresshx-theme-observer.php")
    site.inner.copy(FIXTURE / "twin" / TWIN, f"/var/www/html/wp-content/themes/{TWIN}")
    require(site.php("serve") == {"home": f"http://{HOST}"}, "the site did not move to its container name")
    extractors = install(site, archive)
    activate(site)
    direct = check_direct_requests(site, archive, scratch)
    theme_check = check_theme_check(site, scratch)
    registered = check_registered(site)
    seeded = site.php("seed")
    ids = {str(title): int(value) for title, value in seeded["ids"].items()}
    links = {str(title): str(value) for title, value in seeded["links"].items()}
    pages = check_pages(site, ids, links)
    messages = check_messages(archive, scratch)
    translations = check_translations(site, ids)
    accessibility = run_playwright(site, scratch, ids["Hello & welcome"])
    links_of_rule = check_url_rule(site, scratch)
    external_build = build_external(cli, project)
    external = check_external(site, project, ids, links)
    external_source = check_external_source(cli, project)
    readme = check_readme_theme(site, cli, scratch, ids)
    mbstring = check_mbstring(site, cli, scratch)
    companion = check_companion(site, cli, scratch, ids["Hello & welcome"])
    site.php("activate", TWIN)
    deleted = site.php("delete", SLUG)
    require(deleted == {"result": True, "exists": False, "active": TWIN}, f"deleting the theme gave {deleted!r}")
    return {
        "wordpress": "7.0",
        "install": extractors,
        "directRequests": direct,
        "themeCheck": theme_check,
        "registered": registered,
        "pages": pages,
        "messages": messages,
        "translations": translations,
        "browser": accessibility["pages"],
        "urlRule": links_of_rule,
        "external": {**external_build, **external, **external_source},
        "readmeTheme": readme,
        "withoutMbstring": mbstring,
        "companionPlugin": companion,
        "deleted": True,
    }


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
        # The ZIP that the site below installs holds no secret.
        subprocess.run([sys.executable, str(ROOT / "scripts/security/scan-built-zips.py"), str(project / "dist" / f"{SLUG}.zip")], check=True)
        built["handMade"] = check_hand_made(cli, projects)
        with settings_lane.WordPressSite(f"wordpresshx-theme-{scratch.name[-8:].lower()}") as inner:
            result = exercise(Site(inner), project / "dist" / f"{SLUG}.zip", scratch, cli, project)
    print(json.dumps({"build": built, **result}, sort_keys=True))


if __name__ == "__main__":
    main()
