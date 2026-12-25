#!/usr/bin/env python3
"""Install the examples/first-vertical plugin in WordPress 7.0 and use it.

The wphx entry given as the first argument (packages/cli/build/wphx.js, which
`npm --prefix packages/cli run build` writes) builds the committed example
with `wphx build` (test-first-vertical-build.py, which also checks the ZIP).
This script then starts a fresh WordPress 7.0/MariaDB site from the
repository's pinned images and, in order:

0. runs WP-CLI's `wp i18n make-pot` (the pinned wpCli212Php84 image) on the
   plugin's folder, which must find exactly the hand-written translatable
   messages, and compiles the hand-written German translation
   (recipe-cards-de_DE.po) with `wp i18n make-mo`;
1. installs dist/recipe-cards.zip the way Plugins > Add New Plugin > Upload
   Plugin does (Plugin_Upgrader, run as the web server user) and activates it;
2. over HTTP from this process, checks each part of the plugin: the public
   REST route for a visitor; the editors-only route for a visitor, a
   subscriber and an administrator, whose answer shows that the init action
   ran; the the_title filter on a post's REST title and public page; and the
   settings page for an administrator and a subscriber, including a save with
   a valid nonce and a refused forged nonce; and the three routes whose
   handlers read WordPress through wordpresshx.api (Posts and SiteInfo),
   after the helper has stored published (one with a password), draft,
   pending, scheduled, private and trashed posts, a page, an attachment, a
   revision and a post of a custom type, also for an author and for the
   administrator's cookies without a REST nonce;
3. in Playwright (the pinned image of the blocks lane, with the Gutenberg
   build tooling's playwright package), inserts the block through the block
   inserter, fills it in through its Haxe edit view, publishes, reads the
   public page, edits the block, undoes and redoes the edits with the
   editor's Undo and Redo buttons, saves, reloads the editor and reads the
   page again (first-vertical-playwright.mjs), with SCRIPT_DEBUG on so that
   React's development build reports its warnings, and no error or warning
   in the console;
   then inserts and uses both blocks with the keyboard alone, and runs
   axe-core on their edit views and public pages
   (first-vertical-accessibility-playwright.mjs);
   then, with the German translation installed where language packs go and
   the site language German, reads a card, a labelled title and the settings
   page in German, with `<b>` and `&` of the translations shown as text and
   no `_doing_it_wrong` report (first-vertical-observer.php records them),
   so no translation loaded too early;
4. deactivates and deletes the plugin as the Plugins screen does, and checks
   that its files, its two settings options, its route, its block output and
   its title filter are gone, while an option of a plugin with the same option
   prefix (recipe_cards_pro_license) and the site title are kept.
5. for the wphx build only: installs a second build whose block is named
   acme-kitchen/recipe (test-first-vertical-build.build_namespace_variant,
   which checks that its block.json still names the slug recipe-cards as its
   textdomain) and reads its edit view in German in Playwright: WordPress
   gives the block's editor script the translations of that textdomain;
6. for the wphx build only: starts a second fresh site, WordPress 7.0 on PHP
   7.4 (docker/wordpress/php-floor.Dockerfile), the lowest PHP that the
   plugin's header accepts, and runs steps 1, 2 and 4 there on the same ZIP.
   Every HTTP answer must come from PHP 7.4.33, and PHP must log no error,
   warning, notice or deprecation. Three changed copies of the ZIP then show
   that the check fails on PHP 8 syntax, on a notice and on stray output. The
   editor (step 3) and the German translation are not repeated.

For the wphx build, a Node script also calls the plugin's REST routes through
the client package that the build wrote (first-vertical-client.mjs), as a
visitor and with the administrator's cookies and REST nonce: after step 2 the
routes of Recipe Cards, and after step 5 those of the plugin of
test-rest-client.py, which takes a write, query values and a path with
slashes.

For the wphx build, step 2 also sends hostile requests, in both PHP versions:
the URL of every PHP file of the plugin, hostile and mistyped block attributes
to the block editor's preview route, and a changed settings form. Step 6 ends
with a copy of the ZIP without its protections, where each of them gets
through.

`--php-floor <recipe-cards.zip>` runs step 6 alone on a ZIP that wphx built.

With `--twin <recipe-cards.zip>` instead of the wphx entry, it runs the
WordPress checks (steps 0 to 4) on that ZIP: the hand-written PHP and
JavaScript twin in benchmarks/recipe-cards-php, which
benchmarks/test-recipe-cards-php.sh builds. It skips the wphx build and its
check in test-first-vertical-build.py (file list, permissions, ZIP equal to
the folder, block.json and editor dependencies), which test wphx output. Its
three different expectations: the twin has no WordPressHx runtime, so activation
boots no generated Bootstrap class; it has no report of a value of the wrong
type, so make-pot finds two messages fewer; and its posts/<id> route answers a post it
does not show with the error code of the core REST posts endpoint instead of
the generated adapter's.

Every expected status, JSON body and HTML fragment is written by hand from the
example's source and WordPress 7.0 behavior, named next to each value.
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
import time
import urllib.parse
import zipfile
from concurrent.futures import ThreadPoolExecutor
from importlib import import_module
from pathlib import Path
from typing import Callable

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "scripts/examples"))

first_vertical_build = import_module("test-first-vertical-build")
rest_client = import_module("test-rest-client")

COMPOSE_FILE = ROOT / "docker/wordpress/compose.yml"
PHP_FLOOR_COMPOSE_FILE = ROOT / "docker/wordpress/compose.php-floor.yml"
# Where php-floor.Dockerfile makes PHP log every message.
PHP_ERROR_LOG = "/var/log/wordpresshx-php-errors.log"
IMAGES = json.loads((ROOT / "docker/images.lock.json").read_text(encoding="utf-8"))["images"]
SERVICE = "wordpress-mariadb"
HOST = "wordpress-mariadb"
PLAYWRIGHT_IMAGE = "mcr.microsoft.com/playwright@sha256:6446946a1d9fd62d9ae501312a2d76a43ee688542b21622056a372959b65d63d"
NODE_MODULES = ROOT / "packages/gutenberg/build-tooling/node_modules"
SLUG = "recipe-cards"
PLUGIN = f"{SLUG}/{SLUG}.php"
BOOTSTRAP = "Recipe\\Cards\\Bootstrap"
ADMIN = ("wordpresshx_admin", "wordpresshx-test-only")
SUBSCRIBER = ("wordpresshx_subscriber", "wordpresshx-subscriber-test-only")
AUTHOR = ("wordpresshx_author", "wordpresshx-author-test-only")
SETTINGS_PAGE = f"/wp-admin/options-general.php?page={SLUG}"
OPTIONS = ("recipe_cards_footer", "recipe_cards_show_time")

# WordPress 7.0 REST answers, from rest_authorization_required_code,
# WP_REST_Server::dispatch and rest_validate_integer_value_from_schema.
FORBIDDEN = {"code": "rest_forbidden", "message": "Sorry, you are not allowed to do that."}
NO_ROUTE = {"code": "rest_no_route", "message": "No route was found matching the URL and request method.", "data": {"status": 404}}
OUT_OF_BOUNDS = "grams must be between -2147483648 (inclusive) and 2147483647 (inclusive)"

# (who, route, expected status, expected JSON body). Kitchen.convert rounds
# grams / 28.349523125 to whole ounces: 250 g is 8.82 oz, 1000 g is 35.27 oz.
ROUTE_CASES = (
    (None, "/recipe-cards/v1/convert/250", 200, {"grams": 250, "ounces": 9}),
    (None, "/recipe-cards/v1/convert/1000", 200, {"grams": 1000, "ounces": 35}),
    # The path pattern is \d+, so text matches no route.
    (None, "/recipe-cards/v1/convert/flour", 404, NO_ROUTE),
    # An Int path value outside Haxe's 32-bit range fails the integer schema.
    (
        None,
        "/recipe-cards/v1/convert/2147483648",
        400,
        {
            "code": "rest_invalid_param",
            "message": "Invalid parameter(s): grams",
            "data": {
                "status": 400,
                "params": {"grams": OUT_OF_BOUNDS},
                "details": {"grams": {"code": "rest_out_of_bounds", "message": OUT_OF_BOUNDS, "data": None}},
            },
        },
    ),
    # UserCan(EditPosts): 401 for a visitor, 403 for a
    # subscriber; an administrator gets Kitchen.status, whose open flag only
    # Kitchen.open, the init action, sets.
    (None, "/recipe-cards/v1/kitchen", 401, {**FORBIDDEN, "data": {"status": 401}}),
    ("subscriber", "/recipe-cards/v1/kitchen", 403, {**FORBIDDEN, "data": {"status": 403}}),
    ("admin", "/recipe-cards/v1/kitchen", 200, {"open": True}),
)

RECIPE_TITLE = "Recipe: Lemon pancakes"
LABELLED_TITLE = "Lemon pancakes (recipe)"
PLAIN_TITLE = "Pancake tips"

# options.php trims the submitted text, then Kitchen.cleanFooter keeps the
# first 60 characters and trims again. esc_attr and esc_html write & as &amp;.
SUBMITTED_FOOTER = "  Made in the Recipe Cards test kitchen & lab, with flour, butter, eggs and lemons  "
STORED_FOOTER = "Made in the Recipe Cards test kitchen & lab, with flour, but"
ESCAPED_FOOTER = "Made in the Recipe Cards test kitchen &amp; lab, with flour, but"
# The defaults that CardSettings declares (and the twin's settings.php).
DEFAULT_FOOTER = "Cooked with Recipe Cards"
CARD_CONTENT = '<!-- wp:recipe-cards/recipe {"dish":"Lemon pancakes","minutes":35,"vegetarian":true} /-->'


def text_field(value: str) -> str:
    """The generated text field row (PluginSettingsAdapter), with the value already escaped by esc_attr."""
    return (
        '<tr><th scope="row"><label for="recipe_cards_footer">Card footer</label></th><td>'
        f'<input type="text" id="recipe_cards_footer" name="recipe_cards_footer" value="{value}" class="regular-text">'
        "</td></tr>"
    )


def intro(escaped_footer: str, show_time: bool) -> str:
    """SettingsIntro.render (markup/SettingsIntro.hx) for the saved values, the footer already escaped by esc_html."""
    return (
        '<div class="recipe-cards-intro"><p>Card footer: <strong>' + escaped_footer + "</strong></p>"
        "<p>Show cooking time: <strong>" + ("yes" if show_time else "no") + "</strong></p></div>"
    )


def page_start(escaped_footer: str, show_time: bool) -> str:
    """The page heading, then the intro, then the native form (the generated page method)."""
    return '<div class="wrap"><h1>Recipe Cards</h1>' + intro(escaped_footer, show_time) + '<form action="options.php" method="post">'


def card(escaped_footer: str, show_time: bool) -> str:
    """RecipeCard.render (markup/RecipeCard.hx) for CARD_CONTENT: the cooking time while it is shown, then the footer unless empty.

    The root's class is followed by the generated class, as get_block_wrapper_attributes() merges a
    render.php's own class for a block that sets no other supports.
    """
    return (
        '<article class="recipe-card wp-block-recipe-cards-recipe" data-dish="Lemon pancakes"><h2 class="recipe-card__dish">Lemon pancakes</h2>'
        + ('<p class="recipe-card__time">Ready in 35 minutes</p>' if show_time else "")
        + '<p class="recipe-card__tag">Vegetarian</p>'
        + (f'<p class="recipe-card__footer">{escaped_footer}</p>' if escaped_footer else "")
        + "</article>"
    )


def checkbox_field(checked: bool) -> str:
    return (
        '<tr><th scope="row"><label for="recipe_cards_show_time">Show cooking time</label></th><td>'
        '<input type="checkbox" id="recipe_cards_show_time" name="recipe_cards_show_time" value="1"'
        + (" checked" if checked else "")
        + "></td></tr>"
    )


def require(condition: bool, message: str) -> None:
    if not condition:
        raise SystemExit(message)


class Site:
    """A fresh WordPress 7.0/MariaDB site from the repository's pinned images, on PHP 8.4 or on the PHP floor, 7.4."""

    def __init__(self, php_floor: bool = False) -> None:
        self.php_floor = php_floor
        self.php_version = IMAGES["wordpressPhp74Apache" if php_floor else "wordpress70Php84"]["observedPhpVersion"]
        self.project = f"wordpresshx-first-vertical-{os.getpid()}"
        files = [COMPOSE_FILE, PHP_FLOOR_COMPOSE_FILE] if php_floor else [COMPOSE_FILE]
        self.compose = ["docker", "compose", "--project-name", self.project, *(part for file in files for part in ("--file", str(file))), "--profile", "mariadb"]

    def run(self, *arguments: str) -> str:
        result = subprocess.run([*self.compose, *arguments], text=True, stdout=subprocess.PIPE, stderr=sys.stderr, check=False)
        if result.returncode != 0:
            raise SystemExit(f"docker compose {' '.join(arguments)} exited {result.returncode}:\n{result.stdout}")
        return result.stdout

    def php(self, *arguments: str, user: str | None = None, prints_html: bool = False) -> tuple[str, object]:
        """Run PHP in the WordPress container; return what it printed before its last line, and the last line as JSON.

        Only the plugin installer prints anything before that line (prints_html).
        """
        as_user = ["--user", user] if user else []
        output = self.run("exec", "--no-TTY", *as_user, SERVICE, "php", *arguments).rstrip("\n")
        before, _, last = output.rpartition("\n")
        require(prints_html or before == "", f"php {' '.join(arguments)} printed stray output:\n{before}")
        return before, json.loads(last)

    def php_errors(self) -> str:
        """What PHP logged on the PHP floor site since the last call: every error, warning, notice and deprecation."""
        return self.run("exec", "--no-TTY", SERVICE, "sh", "-c", f"cat {PHP_ERROR_LOG} && : > {PHP_ERROR_LOG}")

    def start(self) -> None:
        subprocess.run([sys.executable, str(ROOT / "scripts/docker/check-image-lock.py")], check=True, stdout=sys.stderr)
        self.down()
        for image in ("mariadb", "wordpress70Php84", *(["wordpressPhp74Apache"] if self.php_floor else [])):
            subprocess.run(["bash", str(ROOT / "scripts/ci/fetch.sh"), "docker", "pull", IMAGES[image]["reference"]], check=True, stdout=sys.stderr)
        subprocess.run([sys.executable, str(ROOT / "scripts/wordpress/verify-distribution.py")], check=True, stdout=sys.stderr)
        subprocess.run([sys.executable, str(ROOT / "scripts/wordpress/start-containers.py"), *self.compose, "up", "--detach", "--wait", "--wait-timeout", "180", "mariadb", SERVICE], check=True, stdout=sys.stderr)
        exec_prefix = " ".join(f"'{part}'" for part in [*self.compose, "exec", "--no-TTY", SERVICE])
        subprocess.run(
            ["bash", "-c", f"source '{ROOT}/scripts/wordpress/wait-for-wordpress.sh' && wait_for_wordpress 120 {exec_prefix}"],
            check=True,
        )

    def copy(self, source: Path, destination: str) -> None:
        self.run("cp", str(source), f"{SERVICE}:{destination}")

    def port(self) -> int:
        address = self.run("port", SERVICE, "80").strip().splitlines()[-1]
        return int(address.rsplit(":", 1)[1])

    def down(self) -> None:
        # --rmi local removes the image built for the PHP floor; the pulled images stay.
        subprocess.run([*self.compose, "down", "--volumes", "--remove-orphans", "--rmi", "local"], capture_output=True, check=False)


class Session:
    """One HTTP client of the site: anonymous, or logged in with WordPress cookies. Redirects are not followed.

    Every answer must come from the site's PHP version, which PHP names in
    X-Powered-By, and carry no output outside its HTML document.
    """

    def __init__(self, port: int, php_version: str) -> None:
        self.port = port
        self.php_version = php_version
        self.cookies: dict[str, str] = {}
        self.rest_nonce: str | None = None

    def request(self, method: str, target: str, form: list[tuple[str, str]] | None = None, body: object = None, prints_notice: bool = False) -> tuple[int, str, str]:
        connection = http.client.HTTPConnection("127.0.0.1", self.port, timeout=60)
        headers = {"Host": HOST}
        if self.cookies:
            headers["Cookie"] = "; ".join(f"{name}={value}" for name, value in self.cookies.items())
        data = None
        if form is not None:
            data = urllib.parse.urlencode(form)
            headers["Content-Type"] = "application/x-www-form-urlencoded"
        elif body is not None:
            data = json.dumps(body)
            headers["Content-Type"] = "application/json"
        if self.rest_nonce is not None and target.startswith("/?rest_route="):
            headers["X-WP-Nonce"] = self.rest_nonce
        connection.request(method, target, body=data, headers=headers)
        response = connection.getresponse()
        for header in response.msg.get_all("Set-Cookie") or []:
            name, _, rest = header.partition("=")
            value = rest.split(";", 1)[0]
            if "expires=Thu, 01-Jan-1970" in header or "Max-Age=0" in header:
                self.cookies.pop(name, None)
            else:
                self.cookies[name] = value
        content = response.read().decode("utf-8")
        location = response.getheader("Location") or ""
        connection.close()
        powered_by = response.getheader("X-Powered-By")
        require(powered_by == f"PHP/{self.php_version}", f"{method} {target} was answered by {powered_by}, not PHP {self.php_version}")
        if "<html" in content and not prints_notice:
            require(
                content.startswith("<!DOCTYPE html") and content.rstrip().endswith("</html>"),
                f"{method} {target} has output outside its HTML document: {content[:200]!r} ... {content[-200:]!r}",
            )
        require(response.status not in (301, 302) or content == "", f"{method} {target} redirects with stray output: {content[:200]!r}")
        return response.status, location, content

    def log_in(self, user: tuple[str, str]) -> None:
        self.request("GET", "/wp-login.php")
        status, _, _ = self.request(
            "POST",
            "/wp-login.php",
            [("log", user[0]), ("pwd", user[1]), ("wp-submit", "Log In"), ("redirect_to", f"http://{HOST}/wp-admin/"), ("testcookie", "1")],
        )
        require(status == 302 and any(name.startswith("wordpress_logged_in_") for name in self.cookies), f"{user[0]} could not log in: {status}")
        # REST requests with cookies need a wp_rest nonce; core's rest-nonce Ajax action gives the logged-in user one.
        status, _, nonce = self.request("GET", "/wp-admin/admin-ajax.php?action=rest-nonce")
        require(status == 200 and re.fullmatch(r"[0-9a-f]{10}", nonce) is not None, f"no REST nonce for {user[0]}: {status} {nonce!r}")
        self.rest_nonce = nonce

    def rest(self, method: str, route: str, body: object = None) -> tuple[int, object]:
        status, _, content = self.request(method, "/?rest_route=" + urllib.parse.quote(route, safe="/"), body=body)
        try:
            # json.loads would accept stray white space around the answer.
            if content != content.strip():
                raise ValueError
            return status, json.loads(content)
        except ValueError:
            raise SystemExit(f"{method} {route} answered {status} with something other than JSON alone:\n{content[:2000]!r}") from None


def install_and_activate(site: Site, package: Path, wordpresshx_runtime: bool) -> dict[str, object]:
    with zipfile.ZipFile(package) as archive:
        files = {name.removeprefix(f"{SLUG}/"): hashlib.sha256(archive.read(name)).hexdigest() for name in archive.namelist()}
    site.copy(package, f"/opt/wordpresshx/{SLUG}.zip")
    html, installed = site.php("/opt/wordpresshx/plugin-zip-wordpress.php", "install", f"/opt/wordpresshx/{SLUG}.zip", "ziparchive", user="www-data", prints_html=True)
    # Plugin_Upgrader::install_strings: the message the upload screen shows after a successful install.
    require("<p>Plugin installed successfully.</p>" in html, html)
    require(
        installed
        == {
            "canUploadPlugins": True,
            "error": None,
            # The installed folder holds exactly the ZIP's files, byte for byte.
            "files": files,
            # get_plugins() reads the name from the main file's plugin header, derived from the slug.
            "name": "Recipe Cards",
            "pclZipLoaded": False,
            # WordPress names the plugin folder after the ZIP's single top-level folder.
            "plugin": PLUGIN,
            "result": True,
            "zipArchiveAvailable": True,
        },
        f"unexpected install: {installed!r}",
    )
    _, activation = site.php("/opt/wordpresshx/activate-plugin.php", PLUGIN, BOOTSTRAP)
    require(
        activation.get("active") is True
        # Only a wphx build has the generated Bootstrap class; the twin has none.
        and activation.get("booted") is wordpresshx_runtime
        and activation.get("error") is None
        and activation.get("outputBytes") == 0
        and activation.get("header", {}).get("Name") == "Recipe Cards",
        f"plugin did not activate cleanly: {activation!r}",
    )
    return {"files": len(files), "activated": True, "requiresPhp": activation["header"]["RequiresPHP"]}


def check_routes(sessions: dict[str | None, Session]) -> list[dict[str, object]]:
    observed = []
    for who, route, expected_status, expected_body in ROUTE_CASES:
        status, body = sessions[who].rest("GET", route)
        require((status, body) == (expected_status, expected_body), f"{who or 'visitor'} GET {route}: {status} {body!r}")
        observed.append({"user": who or "visitor", "route": route, "status": status})
    return observed


# The site title that docker/wordpress/install.php gives wp_install.
SITE_NAME = "WordPressHx SDK Harness"
# The titles first-vertical-wordpress.php stores, oldest first, with KSES off,
# so they are stored as written. Posts reads the raw stored title: the newest
# one keeps "Recipe: " although Kitchen.labelRecipe, a the_title filter,
# would show it as "Lemon <em>pancakes</em> & \"syrup\" (recipe)".
SEEDED_TITLES = [
    "Pancake basics",
    "Waffles for two",
    "Crepes without a pan",
    "Syrup, three ways",
    "Batter that rests",
    'Recipe: Lemon <em>pancakes</em> & "syrup"',
]
# The slugs WordPress gives those titles when it stores them published:
# sanitize_title drops the tags and the punctuation and joins the words with
# hyphens. wp_insert_post gives a draft no slug.
SEEDED_SLUGS = [
    "pancake-basics",
    "waffles-for-two",
    "crepes-without-a-pan",
    "syrup-three-ways",
    "batter-that-rests",
    "recipe-lemon-pancakes-syrup",
]
# Kitchen.post returns null for a post that Posts.find does not return, and the
# generated adapter answers 404 wordpresshx_not_found. The twin answers as the
# core REST posts endpoint does for an id it does not show.
NOT_FOUND = {"code": "wordpresshx_not_found", "message": "Not found.", "data": {"status": 404}}
TWIN_NOT_FOUND = {"code": "rest_post_invalid_id", "message": "Invalid post ID.", "data": {"status": 404}}


def post(post_id: int, post_type: str, status: str, title: str, slug: str, day: int, author: int = 0) -> dict[str, object]:
    """A wordpresshx.api.Post as a route answers it: the enum abstracts type and status are their WordPress names. The site is on UTC.

    A draft that nobody gave a date has none: WordPress stores the date of its last save, and sets the date when it is published.
    The helper runs without a user, so a post that it gives no author has the author 0. A new post was last saved on its own date.
    """
    # get_permalink on a site with plain permalinks; a page has its own query variable.
    link = f"http://{HOST}/?{'page_id' if post_type == 'page' else 'p'}={post_id}"
    saved = f"2020-01-{day:02}T12:00:00Z"
    return {
        "id": post_id,
        "type": post_type,
        "status": status,
        "title": title,
        "slug": slug,
        "link": link,
        "date": "" if status == "draft" else saved,
        "authorId": author,
        "parentId": 0,
        "menuOrder": 0,
        "modified": saved,
    }


def check_wordpress_api(site: Site, sessions: dict[str | None, Session], not_found: dict[str, object]) -> dict[str, object]:
    """Kitchen.latest, Kitchen.drafts and Kitchen.post (Posts and SiteInfo) over HTTP, against stored posts.

    Besides the visitor, the subscriber and the administrator, it uses an
    author, who owns two drafts, and the administrator's cookies without a
    REST nonce, which WordPress treats as a visitor (rest_cookie_check_errors).
    """
    _, ids = site.php("/opt/wordpresshx/first-vertical-wordpress.php", "posts", *AUTHOR)
    require(ids["titles"] == SEEDED_TITLES, f"the helper stored other titles: {ids['titles']!r}")
    require(ids["hostileTitle"] == HOSTILE_TITLE, f"the helper stored another hostile title: {ids['hostileTitle']!r}")
    require(ids["author"] == {"roles": ["author"], "editPosts": True, "editOthersPosts": False}, f"unexpected author: {ids['author']!r}")
    # The kinds of post that Posts must never return, as WordPress stored them.
    require(
        ids["stored"]
        == {
            "draft": "post/draft",
            "pending": "post/pending",
            "future": "post/future",
            "private": "post/private",
            "trashed": "post/trash",
            "page": "page/publish",
            "attachment": "attachment/inherit",
            "revision": "revision/inherit",
            "custom": "wphx_cookbook/publish",
            "protected": "post/publish",
        },
        f"the helper stored other posts: {ids['stored']!r}",
    )
    require(ids["protectedPassword"] == "lemon", f"the helper stored no password: {ids['protectedPassword']!r}")
    author = Session(sessions[None].port, sessions[None].php_version)
    author.log_in(AUTHOR)
    no_nonce = Session(sessions[None].port, sessions[None].php_version)
    no_nonce.cookies = dict(sessions["admin"].cookies)
    users = {**sessions, "author": author, "admin-no-nonce": no_nonce}

    # Posts.list(Post, {perPage: 5}): the five newest published blog posts, newest
    # first. The drafts and the private post are newer but not published, and
    # the trashed post is not published either; the page is another type.
    latest = {
        "site": SITE_NAME,
        "posts": [post(ids["published"][index], "post", "publish", SEEDED_TITLES[index], SEEDED_SLUGS[index], index + 1) for index in (5, 4, 3, 2, 1)],
    }
    for who, session in users.items():
        status, body = session.rest("GET", "/recipe-cards/v1/latest")
        require((status, body) == (200, latest), f"{who or 'visitor'} GET /latest: {status} {body!r}")

    # Posts.list(Post, {status: Draft, perPage: 2}) behind UserCan(EditPosts).
    # WP_Query's perm=editable keeps others' drafts only for a user who can
    # edit others' posts, so the author gets a full page of their own two
    # drafts, not the two newer drafts by others that read_post would drop.
    drafts = {
        None: (401, {**FORBIDDEN, "data": {"status": 401}}),
        "admin-no-nonce": (401, {**FORBIDDEN, "data": {"status": 401}}),
        "subscriber": (403, {**FORBIDDEN, "data": {"status": 403}}),
        "author": (
            200,
            [
                post(ids["authorDrafts"][1], "post", "draft", "Draft: author's bread", "", 6, ids["authorId"]),
                post(ids["authorDrafts"][0], "post", "draft", "Draft: author's soup", "", 5, ids["authorId"]),
            ],
        ),
        "admin": (
            200,
            [
                post(ids["staffDraft"], "post", "draft", "Draft: staff menu", "", 10, 1),
                post(ids["draft"], "post", "draft", "Draft: tomorrow", "", 8),
            ],
        ),
    }
    for who, expected in drafts.items():
        answer = users[who].rest("GET", "/recipe-cards/v1/drafts")
        require(answer == expected, f"{who or 'visitor'} GET /drafts: {answer!r}")

    # Posts.find(Post, id) ?? Posts.find(Page, id): published posts and pages for everyone; a draft or a
    # private post only for a user that read_post allows: the administrator,
    # and the author for their own draft. Never a trashed post, an attachment,
    # a revision, a custom type or a missing id, not even for the administrator:
    # those answer 404.
    visible: list[tuple[int, dict[str, object], tuple[str | None, ...]]] = [
        (ids["published"][5], post(ids["published"][5], "post", "publish", SEEDED_TITLES[5], SEEDED_SLUGS[5], 6), tuple(users)),
        (ids["published"][0], post(ids["published"][0], "post", "publish", SEEDED_TITLES[0], SEEDED_SLUGS[0], 1), tuple(users)),
        (ids["page"], post(ids["page"], "page", "publish", "About the kitchen", "about-the-kitchen", 12), tuple(users)),
        (ids["authorDrafts"][1], post(ids["authorDrafts"][1], "post", "draft", "Draft: author's bread", "", 6, ids["authorId"]), ("author", "admin")),
        (ids["draft"], post(ids["draft"], "post", "draft", "Draft: tomorrow", "", 8), ("admin",)),
        (ids["staffDraft"], post(ids["staffDraft"], "post", "draft", "Draft: staff menu", "", 10, 1), ("admin",)),
        (ids["private"], post(ids["private"], "post", "private", "Private: family recipe", "private-family-recipe", 9), ("admin",)),
    ]
    nobody = [ids["trashed"], ids["attachment"], ids["revision"], ids["custom"], 999999]
    observed = 0
    for who, session in users.items():
        expected = {post_id: ((200, body) if who in readers else (404, not_found)) for post_id, body, readers in visible}
        for post_id in nobody:
            expected[post_id] = (404, not_found)
        for post_id, expected_answer in expected.items():
            answer = session.rest("GET", f"/recipe-cards/v1/posts/{post_id}")
            require(answer == expected_answer, f"{who or 'visitor'} GET /posts/{post_id}: {answer!r}")
            observed += 1
    latest_recipes = check_latest_recipes(users, ids["protected"])
    return {"latest": len(latest["posts"]), "draftAnswers": len(drafts), "postLookups": observed, "latestRecipes": latest_recipes}


# The oldest published post that the posts helper stores, as a user with
# unfiltered_html may: markup and an event handler in a title.
HOSTILE_TITLE = '<script>alert("latest")</script> & <img src=x onerror=alert(1)>'
# The eight published blog posts as the latest recipes block lists them,
# newest first: each stored title through esc_html, written by hand. The last
# is password-protected; its title is listed as core REST lists it, which
# check_latest_recipes compares.
LATEST_ITEMS = [
    "Recipe: Lemon &lt;em&gt;pancakes&lt;/em&gt; &amp; &quot;syrup&quot;",
    "Batter that rests",
    "Syrup, three ways",
    "Crepes without a pan",
    "Waffles for two",
    "Pancake basics",
    "&lt;script&gt;alert(&quot;latest&quot;)&lt;/script&gt; &amp; &lt;img src=x onerror=alert(1)&gt;",
    "Secret soup",
]


def latest_recipes(items: list[str]) -> str:
    """The latest recipes block (markup/LatestRecipesList.hx) for these already-escaped titles.

    The root's class is followed by the generated class: get_block_wrapper_attributes() puts the
    render function's own class first and the classes of core's block supports after it.
    """
    listed = "".join(f'<li class="latest-recipes__item">{item}</li>' for item in items)
    return (
        '<section class="latest-recipes wp-block-recipe-cards-latest-recipes"><h2 class="latest-recipes__title">Latest recipes</h2>'
        f'<ul class="latest-recipes__list">{listed}</ul></section>'
    )


def check_latest_recipes(users: dict[str | None, Session], protected: int) -> dict[str, object]:
    """The latest recipes block on public pages: Kitchen.newest reads Posts.list(Post, {perPage: count}).

    Pages hold the blocks, so the block's own pages are not blog posts it
    could list. Every user gets the same list: only published blog posts,
    with the password-protected one, never the drafts (not even the author's
    own, or the administrator's), the pending or scheduled post, the private
    post, the trashed post, the page or the custom type. The titles are the
    raw stored ones, escaped as text.
    """
    admin = users["admin"]
    # Core REST lists the password-protected post with its title, without the
    # "Protected:" label of the_title (Posts.hx says Posts does the same).
    status, listed = users[None].rest("GET", f"/wp/v2/posts/{protected}")
    require(status == 200 and listed["title"]["rendered"] == LATEST_ITEMS[-1], f"core REST lists the protected post as {status} {listed!r}")
    pages = {
        # The default count, 3.
        "default": ("<!-- wp:recipe-cards/latest-recipes /-->", LATEST_ITEMS[:3]),
        # More than there are: all eight, the hostile and the protected title last.
        "ten": ('<!-- wp:recipe-cards/latest-recipes {"count":10} /-->', LATEST_ITEMS),
        # Posts.list reads at least one post.
        "zero": ('<!-- wp:recipe-cards/latest-recipes {"count":0} /-->', LATEST_ITEMS[:1]),
        # An additional CSS class, which WordPress gives every block (supports.customClassName),
        # reaches the server-rendered wrapper element.
        "compact": ('<!-- wp:recipe-cards/latest-recipes {"className":"is-compact"} /-->', LATEST_ITEMS[:3]),
    }
    links: dict[str, str] = {}
    for name, (content, _) in pages.items():
        status, created = admin.rest("POST", "/wp/v2/pages", {"title": f"Latest recipes {name}", "status": "publish", "content": content})
        require(status == 201, f"creating the latest recipes page {name}: {status} {created!r}")
        links[name] = created["link"]
    for who, session in users.items():
        for name, (_, items) in pages.items():
            page = public_page(session, links[name])
            sections = re.findall(r'<section class="latest-recipes[ "].*?</section>', page, re.S)
            if name == "compact" and len(sections) == 1:
                # The additional class comes after the root's own class, among the supports'
                # classes, whose order is core's (the order WordPress registers its supports).
                classes = re.match(r'<section class="([^"]*)"', sections[0])
                tokens = classes.group(1).split(" ") if classes else []
                require(
                    tokens[:1] == ["latest-recipes"] and sorted(tokens[1:]) == ["is-compact", "wp-block-recipe-cards-latest-recipes"],
                    f"{who or 'visitor'} latest recipes page {name} has the classes {tokens!r}",
                )
                sections = [sections[0].replace(f'class="{classes.group(1)}"', 'class="latest-recipes wp-block-recipe-cards-latest-recipes"', 1)]
            require(sections == [latest_recipes(items)], f"{who or 'visitor'} latest recipes page {name}: {sections!r}")
            require("<script>alert(" not in page and "<img src=x" not in page, f"{who or 'visitor'} page {name} shows the hostile title as markup")
            require(
                "Pending: chef review" not in page and "Scheduled: spring menu" not in page,
                f"{who or 'visitor'} latest recipes page {name} lists a pending or scheduled post",
            )
    return {"pages": len(pages), "users": len(users), "link": links["ten"]}


def public_page(session: Session, link: str) -> str:
    parsed = urllib.parse.urlsplit(link)
    require(parsed.netloc == HOST, f"unexpected post link {link}")
    status, _, content = session.request("GET", parsed.path + ("?" + parsed.query if parsed.query else ""))
    require(status == 200, f"public page {link} returned {status}")
    return content


def check_title_filter(admin: Session, visitor: Session) -> dict[str, object]:
    """Kitchen.labelRecipe on the_title: the stored title stays as written; WordPress shows the labelled one."""
    created = {}
    for title in (RECIPE_TITLE, PLAIN_TITLE):
        status, post = admin.rest("POST", "/wp/v2/posts", {"title": title, "status": "publish", "content": "<!-- wp:paragraph --><p>Whisk, rest, fry.</p><!-- /wp:paragraph -->"})
        require(status == 201 and post["title"]["raw"] == title, f"creating {title!r}: {status} {post!r}")
        created[title] = post
    expected = {RECIPE_TITLE: LABELLED_TITLE, PLAIN_TITLE: PLAIN_TITLE}
    for title, post in created.items():
        status, public = visitor.rest("GET", f"/wp/v2/posts/{post['id']}")
        require(status == 200 and public["title"]["rendered"] == expected[title], f"REST title of {title!r}: {public.get('title')!r}")
        page = public_page(visitor, post["link"])
        require(expected[title] in page, f"the public page of {title!r} does not show {expected[title]!r}")
    require(RECIPE_TITLE not in public_page(visitor, created[RECIPE_TITLE]["link"]).split("<body", 1)[1], "the unlabelled title reached the page body")
    return {"recipePost": created[RECIPE_TITLE]["id"], "link": created[RECIPE_TITLE]["link"]}


def nonce(page: str) -> str:
    match = re.search(r'name="_wpnonce" value="([0-9a-f]+)"', page)
    require(match is not None, "the settings page has no Settings API nonce field")
    return match.group(1)


def save_settings(session: Session, page_nonce: str, fields: list[tuple[str, str]]) -> tuple[int, str, str]:
    return session.request(
        "POST",
        "/wp-admin/options.php",
        [("option_page", SLUG), ("action", "update"), ("_wpnonce", page_nonce), ("_wp_http_referer", SETTINGS_PAGE), *fields, ("submit", "Save Changes")],
    )


def check_settings(site: Site, admin: Session, subscriber: Session, visitor: Session) -> list[str]:
    """The Settings > Recipe Cards page, from WordPress 7.0's Settings API and options.php behavior, and its readers."""

    def stored() -> object:
        return site.php("/opt/wordpresshx/first-vertical-wordpress.php", "options", *OPTIONS)[1]

    # A published post with a recipe card, whose public page the settings change.
    status, post = admin.rest("POST", "/wp/v2/posts", {"title": "Card settings", "status": "publish", "content": CARD_CONTENT})
    require(status == 201, f"creating the card post: {status} {post!r}")

    def readers() -> tuple[object, str]:
        """What the public card route answers, and the card on the post's public page."""
        status, answer = visitor.rest("GET", "/recipe-cards/v1/card")
        require(status == 200, f"the card route answered {status}: {answer!r}")
        return answer, public_page(visitor, post["link"])

    # Before anything is saved, the route, the block, the page and its fields
    # show the declared defaults: the default footer and the cooking time.
    answer, page = readers()
    require(answer == {"footer": DEFAULT_FOOTER, "showTime": True}, f"the card route answered {answer!r} before saving")
    require(card(DEFAULT_FOOTER, True) in page, "the card does not show the default footer and cooking time")
    status, _, page = admin.request("GET", SETTINGS_PAGE)
    require(status == 200, f"administrator got {status} for the settings page")
    require("<a href='options-general.php?page=recipe-cards'" in page and ">Recipe Cards</a>" in page, "Settings menu entry is missing")
    require(page_start(DEFAULT_FOOTER, True) in page, "page heading, intro with the defaults, or form differs")
    require("<input type='hidden' name='option_page' value='recipe-cards' />" in page, "settings group field is missing")
    require(text_field(DEFAULT_FOOTER) in page and checkbox_field(True) in page, "default fields differ")
    require(stored() == {"recipe_cards_footer": None, "recipe_cards_show_time": None}, "options exist before saving")

    # A valid save with the cooking time unticked: options.php checks the
    # nonce and capability, trims, and runs each value through its sanitizer.
    # The first save of an option goes through update_option and add_option,
    # which stores false as an empty string.
    status, location, _ = save_settings(admin, nonce(page), [("recipe_cards_footer", SUBMITTED_FOOTER)])
    require(status == 302 and location.endswith(SETTINGS_PAGE + "&settings-updated=true"), f"valid save returned {status} {location}")
    require(stored() == {"recipe_cards_footer": STORED_FOOTER, "recipe_cards_show_time": ""}, f"valid save stored {stored()!r}")
    status, _, page = admin.request("GET", SETTINGS_PAGE + "&settings-updated=true")
    require("<p><strong>Settings saved.</strong></p>" in page, "Settings saved. notice is missing")
    require(text_field(ESCAPED_FOOTER) in page and checkbox_field(False) in page, "saved fields differ")
    require(page_start(ESCAPED_FOOTER, False) in page, "the intro does not show the saved values")
    require(STORED_FOOTER not in page, "the footer reached the page without escaping")
    # The public card shows the saved footer, escaped, and no cooking time.
    answer, public = readers()
    require(answer == {"footer": STORED_FOOTER, "showTime": False}, f"the card route answered {answer!r} after saving")
    require(card(ESCAPED_FOOTER, False) in public, "the card does not show the saved footer without the cooking time")
    require(STORED_FOOTER not in public, "the footer reached the public page without escaping")

    # Ticking the box again shows the cooking time again.
    status, location, _ = save_settings(admin, nonce(page), [("recipe_cards_footer", STORED_FOOTER), ("recipe_cards_show_time", "1")])
    require(status == 302, f"second save returned {status} {location}")
    require(stored() == {"recipe_cards_footer": STORED_FOOTER, "recipe_cards_show_time": "1"}, f"second save stored {stored()!r}")
    answer, public = readers()
    require(answer == {"footer": STORED_FOOTER, "showTime": True}, f"the card route answered {answer!r} after ticking the box")
    require(card(ESCAPED_FOOTER, True) in public, "the card does not show the cooking time again")

    # check_admin_referer refuses a forged nonce before anything is stored.
    status, _, content = save_settings(admin, "0123456789", [("recipe_cards_footer", "forged"), ("recipe_cards_show_time", "1")])
    require(status == 403 and "The link you followed has expired." in content, f"forged nonce returned {status}")
    require(stored()["recipe_cards_footer"] == STORED_FOOTER, "the forged save changed the footer")

    # add_options_page and options.php refuse a user without manage_options.
    status, _, content = subscriber.request("GET", SETTINGS_PAGE)
    require(status == 403 and "Sorry, you are not allowed to access this page." in content, f"subscriber got {status} for the page")
    status, _, content = save_settings(subscriber, nonce(page), [("recipe_cards_footer", "subscriber")])
    require(status == 403 and "You need a higher level of permission." in content, f"subscriber got {status} from options.php")
    require(stored()["recipe_cards_footer"] == STORED_FOOTER, "the subscriber changed the footer")

    # Back to the default values, which the editor check's cards show.
    status, _, page = admin.request("GET", SETTINGS_PAGE)
    status, location, _ = save_settings(admin, nonce(page), [("recipe_cards_footer", DEFAULT_FOOTER), ("recipe_cards_show_time", "1")])
    require(status == 302, f"restoring the defaults returned {status} {location}")
    answer, public = readers()
    require(answer == {"footer": DEFAULT_FOOTER, "showTime": True} and card(DEFAULT_FOOTER, True) in public, "the defaults were not restored")
    return [
        "route-block-page-and-fields-show-defaults",
        "valid-nonce-saves-sanitized-values-intro-follows",
        "card-shows-saved-footer-escaped-and-time-toggles",
        "forged-nonce-refused",
        "subscriber-refused-page",
        "subscriber-refused-options-php",
    ]


# WP-CLI from the repository's image lock, for `wp i18n make-pot` and `make-mo`.
wp_i18n = import_module("wp_i18n")
GERMAN_PO = ROOT / "scripts/examples/recipe-cards-de_DE.po"

# Hand-written from the example's source and the twin: each translatable
# message as (msgctxt, msgid, msgid_plural). RecipeCard.render and
# SettingsIntro.render (markup lane), Kitchen.labelRecipe (stock Haxe lane),
# and the settings page title, menu title and field labels (the generated
# adapter). The twin writes the same calls by hand.
SHARED_MESSAGES = {
    ("post title", "%1$s (recipe)", None),
    (None, "Ready in %1$d minute", "Ready in %1$d minutes"),
    (None, "Vegetarian", None),
    (None, "Card footer:", None),
    (None, "Show cooking time:", None),
    (None, "yes", None),
    (None, "no", None),
    (None, "Recipe Cards", None),
    (None, "Card footer", None),
    (None, "Show cooking time", None),
    (None, "Latest recipes", None),
    (None, "No recipes yet.", None),
}
# The generated sanitize callbacks report a value of the wrong type; the twin has no such report.
GENERATED_MESSAGES = {
    (None, "%1$s: the submitted value is not text; the saved value was kept.", None),
    (None, "%1$s: the submitted value is not a checkbox value; the saved value was kept.", None),
}
# The block's edit view, in the editor script: RecipeEditor.edit (tr and trn,
# compiled by Genes) and the twin's index.js (__ and _n). Its cooking time is
# the card's "Ready in" message and its Vegetarian switch's label is the card's
# tag, so make-pot merges each pair.
EDITOR_MESSAGES = {
    (None, "Dish", None),
    (None, "Add 5 minutes", None),
}
# Only RecipeEditor's PlainText has a placeholder; the twin's TextControl has a label.
GENERATED_EDITOR_MESSAGES = {(None, "Dish name", None)}


def check_extraction(package: Path, scratch: Path, wordpresshx_runtime: bool) -> dict[str, object]:
    """WP-CLI's `wp i18n make-pot` on the plugin's folder finds exactly the hand-written messages, in PHP and the editor script."""
    work = scratch / "extraction"
    with zipfile.ZipFile(package) as archive:
        archive.extractall(work)
    entries, warnings_text, pot = wp_i18n.make_pot(work, SLUG)
    found = set(entries)
    expected = SHARED_MESSAGES | EDITOR_MESSAGES | (GENERATED_MESSAGES | GENERATED_EDITOR_MESSAGES if wordpresshx_runtime else set())
    require(found == expected, f"make-pot found other messages:\n  missing {sorted(expected - found, key=str)}\n  extra {sorted(found - expected, key=str)}")
    # make-pot gives a translators: comment to every call on the comment's line and the next.
    commented = {message[1] for message, comments in entries.items() if any(comment.startswith("translators: ") for comment in comments)}
    expected_commented = {"yes", "Ready in %1$d minute"} | (
        {message[1] for message in GENERATED_MESSAGES} if wordpresshx_runtime else {"%1$s (recipe)"}
    )
    require(commented == expected_commented, f"make-pot found translators: comments for {sorted(commented)}, not {sorted(expected_commented)}")
    # A plain tr after a commented one in the same template gets no comment: "Vegetarian" after the cooking
    # time in RecipeCard.render, and "no" after "yes" in SettingsIntro.render, each printed on one PHP line
    # before reflaxe.php put a commented call on its own line after its comment.
    for msgid in ("Vegetarian", "no"):
        comments = next(comments for message, comments in entries.items() if message[1] == msgid)
        require(comments == [], f"the plain {msgid!r} got the translators: comment of an earlier text: {comments!r}")
    if wordpresshx_runtime:
        # The comment tr writes for a value, named by its last field (markup/RecipeCard.hx), and the
        # `comment` option of tr("yes", ...) (markup/SettingsIntro.hx).
        for msgid, comment in (
            ("Ready in %1$d minute", "translators: %1$d: minutes"),
            ("yes", "translators: whether cards show the cooking time"),
        ):
            comments = next(comments for message, comments in entries.items() if message[1] == msgid)
            require(comments == [comment], f"the translators: comment of {msgid!r} is {comments!r}")
    # make-pot warns about a text with placeholders and no translators: comment
    # before it. Stock Haxe cannot write one for the title filter's text in the
    # private runtime (wordpresshx-khj.1.54); every other text has one.
    warnings = [line for line in warnings_text.splitlines() if "translators:" in line]
    expected_warnings = 1 if wordpresshx_runtime else 0
    require(
        len(warnings) == expected_warnings and all('"%1$s (recipe)"' in line for line in warnings),
        f"make-pot translators: warnings differ from the expected {expected_warnings}:\n{warnings_text}",
    )
    return {"messages": len(found), "missingTranslatorsComments": len(warnings), "pot": pot}


def make_german(scratch: Path, pot: Path, wordpresshx_runtime: bool) -> dict[str, object]:
    """The hand-written German translation, with the built plugin's references, compiled by WP-CLI, not by WordPressHx."""
    work = scratch / "languages"
    work.mkdir()
    (work / pot.name).write_bytes(pot.read_bytes())
    compiled = wp_i18n.translate(work, work / pot.name, GERMAN_PO, SLUG)
    # make-json writes one file for each script, named after the md5 of its path in the plugin, where
    # load_script_textdomain() looks: the generated editor/editor.js, or the twin's build/recipe/index.js.
    script = "editor/editor.js" if wordpresshx_runtime else "build/recipe/index.js"
    expected = [work / "compiled" / f"{SLUG}-de_DE-{hashlib.md5(script.encode()).hexdigest()}.json"]
    require(compiled["json"] == expected, f"make-json wrote {compiled['json']}, not {expected}")
    return {"plugin": compiled["mo"], "json": compiled["json"], "core": wp_i18n.core_mo(scratch / "core-language")}


# WordPress 7.0's _load_textdomain_just_in_time() reports a domain whose
# translations load before after_setup_theme through _doing_it_wrong(). The
# test site runs without WP_DEBUG, so a must-use plugin records those reports.
OBSERVER = ROOT / "scripts/examples/first-vertical-observer.php"
OBSERVER_PLUGIN = "/var/www/html/wp-content/mu-plugins/wordpresshx-observer.php"
OBSERVER_LOG = "/tmp/wordpresshx-doing-it-wrong.log"


def doing_it_wrong(site: Site) -> list[str]:
    """The _doing_it_wrong() reports the observer recorded since the last call, which empties its log."""
    return site.run("exec", "--no-TTY", SERVICE, "sh", "-c", f"cat {OBSERVER_LOG} 2>/dev/null; rm -f {OBSERVER_LOG}").splitlines()


def check_german(site: Site, scratch: Path, admin: Session, visitor: Session, mo: dict[str, object], latest_link: str) -> list[str]:
    """In German, every translated text shows, and < > and & in a translation show as text where server HXX or the settings code prints it."""
    install_german(site, mo)
    _, language = site.php("/opt/wordpresshx/first-vertical-wordpress.php", "language", "de_DE")
    require(language == {"WPLANG": "de_DE"}, f"setting the site language failed: {language!r}")
    site.run("exec", "--no-TTY", SERVICE, "mkdir", "-p", "/var/www/html/wp-content/mu-plugins")
    site.copy(OBSERVER, OBSERVER_PLUGIN)
    try:
        # The observer's own too-early __() call shows that it records the report. WordPress also prints it as a notice.
        status, _, _ = visitor.request("GET", "/?wordpresshx_translate_early=1", prints_notice=True)
        control = doing_it_wrong(site)
        require(
            status == 200 and any(line.startswith("_load_textdomain_just_in_time: ") and "recipe-cards" in line for line in control),
            f"the observer did not record a too-early translation load: {status} {control!r}",
        )
        status, post = admin.rest(
            "POST",
            "/wp/v2/posts",
            {"title": "Recipe: Tofu", "status": "publish", "content": '<!-- wp:recipe-cards/recipe {"dish":"Tofu","minutes":1,"vegetarian":true} /-->'},
        )
        require(status == 201, f"creating the German card post: {status} {post!r}")
        page = public_page(visitor, post["link"])
        for expected in (
            # _n chooses the singular form for one minute.
            '<p class="recipe-card__time">Fertig in 1 Minute</p>',
            '<p class="recipe-card__tag">&lt;b&gt;Vegetarisch&lt;/b&gt;</p>',
            "Tofu (Rezept)",
        ):
            require(expected in page, f"the German card page lacks {expected!r}")
        status, _, settings = admin.request("GET", SETTINGS_PAGE)
        require(status == 200, f"the German settings page returned {status}")
        for expected in (
            "<h1>Rezeptkarten &amp; mehr</h1>",
            ">Rezeptkarten &amp; mehr</a>",
            '<label for="recipe_cards_footer">Fußzeile &lt;b&gt;&amp;&lt;/b&gt; Karte</label>',
            '<label for="recipe_cards_show_time">Kochzeit zeigen</label>',
            '<div class="recipe-cards-intro"><p>Fußzeile: <strong>',
            "<p>Kochzeit zeigen: <strong>ja</strong></p>",
        ):
            require(expected in settings, f"the German settings page lacks {expected!r}")
        latest = public_page(visitor, latest_link)
        require('<h2 class="latest-recipes__title">Neueste Rezepte</h2>' in latest, "the German latest recipes page lacks its heading")
        for name, content in (("card page", page), ("settings page", settings)):
            require("<b>" not in content, f"a translation's <b> reached the {name} as markup")
        # The block's edit view in the editor, from the editor script's JSON translation.
        editor = run_playwright(site, scratch, "first-vertical-german-playwright.mjs", "german-editor", [str(post["id"]), "recipe-cards/recipe"])
        # Creating the post, the card page and the settings page: no translations loaded too early, nothing else done wrong.
        reports = doing_it_wrong(site)
        require(reports == [], f"WordPress reported _doing_it_wrong with the plugin active: {reports!r}")
    finally:
        site.run("exec", "--no-TTY", SERVICE, "rm", "-f", OBSERVER_PLUGIN, OBSERVER_LOG)
        site.php("/opt/wordpresshx/first-vertical-wordpress.php", "language", "default")
    require(editor.get("editView") == "german-escaped", f"German edit view: {editor!r}")
    return [
        "card-singular-and-tag-escaped",
        "title-filter",
        "settings-title-menu-labels-intro-escaped",
        "latest-recipes-heading",
        "edit-view-german-escaped",
        "no-doing-it-wrong-reports",
    ]


def install_german(site: Site, mo: dict[str, object]) -> None:
    """The German core translation, and the plugin's .mo and JSON files where WordPress.org language packs put them."""
    site.run("exec", "--no-TTY", SERVICE, "mkdir", "-p", "/var/www/html/wp-content/languages/plugins")
    site.copy(mo["core"], "/var/www/html/wp-content/languages/de_DE.mo")
    # No load_plugin_textdomain is needed.
    site.copy(mo["plugin"], f"/var/www/html/wp-content/languages/plugins/{SLUG}-de_DE.mo")
    for json_file in mo["json"]:
        site.copy(json_file, f"/var/www/html/wp-content/languages/plugins/{json_file.name}")


def check_namespace_variant(site: Site, scratch: Path, admin: Session, package: Path, mo: dict[str, object]) -> str:
    """Recipe Cards with its block named acme-kitchen/recipe: its edit view is German, because block.json names the slug.

    WordPress gives the block's editor script the translations of block.json's
    textdomain; with the namespace there instead of the slug, the edit view
    would stay English. Deleting the main plugin removed its language files,
    so they are installed again.
    """
    install_and_activate(site, package, True)
    install_german(site, mo)
    _, language = site.php("/opt/wordpresshx/first-vertical-wordpress.php", "language", "de_DE")
    require(language == {"WPLANG": "de_DE"}, f"setting the site language failed: {language!r}")
    try:
        status, post = admin.rest(
            "POST",
            "/wp/v2/posts",
            {"title": "Tofu", "status": "draft", "content": '<!-- wp:acme-kitchen/recipe {"dish":"Tofu","minutes":1,"vegetarian":true} /-->'},
        )
        require(status == 201, f"creating the namespace variant's post: {status} {post!r}")
        evidence = run_playwright(site, scratch, "first-vertical-german-playwright.mjs", "namespace-editor", [str(post["id"]), "acme-kitchen/recipe"])
        require(evidence.get("editView") == "german-escaped", f"German edit view of acme-kitchen/recipe: {evidence!r}")
    finally:
        site.php("/opt/wordpresshx/first-vertical-wordpress.php", "language", "default")
        site.php("/opt/wordpresshx/plugin-zip-wordpress.php", "remove", PLUGIN, user="www-data")
    return "acme-kitchen-recipe-edit-view-german"


def call_client(site: Site, project: Path, slug: str, admin: Session) -> str:
    """Call the routes of `slug` with the client package that wphx wrote into the project."""
    headers = {"Cookie": "; ".join(f"{name}={value}" for name, value in admin.cookies.items()), "X-WP-Nonce": admin.rest_nonce}
    result = subprocess.run(
        ["node", str(ROOT / "scripts/examples/first-vertical-client.mjs"), slug, str(project / "dist" / f"{slug}-client"), f"http://127.0.0.1:{site.port()}/?rest_route=/"],
        env={**os.environ, "WORDPRESSHX_TEST_HEADERS": json.dumps(headers)},
        stderr=sys.stderr,
        check=False,
    )
    require(result.returncode == 0, f"the REST client of {slug} failed in WordPress")
    return "passed"


def check_write_client(site: Site, project: Path, admin: Session) -> str:
    """Install the plugin of test-rest-client.py and call its routes with its client."""
    slug = rest_client.SLUG
    site.copy(project / "dist" / f"{slug}.zip", f"/opt/wordpresshx/{slug}.zip")
    _, installed = site.php("/opt/wordpresshx/plugin-zip-wordpress.php", "install", f"/opt/wordpresshx/{slug}.zip", "ziparchive", user="www-data", prints_html=True)
    require(installed["result"] is True, f"{slug} did not install: {installed!r}")
    _, activation = site.php("/opt/wordpresshx/activate-plugin.php", f"{slug}/{slug}.php", "Workshop\\Desk\\Bootstrap")
    require(activation.get("active") is True and activation.get("error") is None, f"{slug} did not activate: {activation!r}")
    return call_client(site, project, slug, admin)


def run_playwright(site: Site, scratch: Path, script: str, name: str, arguments: list[str]) -> dict[str, object]:
    """Run one Playwright script of scripts/examples against the site; it writes its evidence as JSON."""
    tooling = scratch / name
    tooling.mkdir()
    for source in (ROOT / "scripts/examples" / script, ROOT / "scripts/testing/accessibility.mjs"):
        shutil.copyfile(source, tooling / source.name)
    result = subprocess.run(
        [
            "docker", "run", "--rm", "--network", f"{site.project}_default", "--ipc=host",
            # node_modules sits beside the script directory, not inside it, so
            # Docker creates no mount point in the host directory; Node finds
            # playwright in /work/node_modules from /work/tooling.
            "--mount", f"type=bind,src={tooling},dst=/work/tooling",
            "--mount", f"type=bind,src={NODE_MODULES},dst=/work/node_modules,readonly",
            "-w", "/work/tooling", PLAYWRIGHT_IMAGE,
            "node", script, f"http://{HOST}", *arguments, "/work/tooling/evidence.json",
        ],
        stdout=sys.stderr,
        stderr=sys.stderr,
        check=False,
    )
    require(result.returncode == 0, f"the Playwright check {script} exited {result.returncode} (137 means the container was killed)")
    evidence = json.loads((tooling / "evidence.json").read_text())
    require(evidence.get("outcome") == "passed", f"{script} failed: {evidence!r}")
    return evidence


def run_editor(site: Site, scratch: Path) -> dict[str, object]:
    # SCRIPT_DEBUG makes WordPress load React's development build, which
    # reports React's warnings; the script fails on any of them.
    _, on = site.php("/opt/wordpresshx/first-vertical-wordpress.php", "script-debug", "on")
    require(on == {"scriptDebug": True}, f"unexpected SCRIPT_DEBUG change: {on!r}")
    try:
        return run_playwright(site, scratch, "first-vertical-playwright.mjs", "playwright", [])
    finally:
        site.php("/opt/wordpresshx/first-vertical-wordpress.php", "script-debug", "off")


# An option of a plugin whose slug extends recipe-cards: it has the plugin's
# option prefix, recipe_cards_, but the plugin does not own it.
DECOY_OPTION = ("recipe_cards_pro_license", "pro-license-key")


def remove_and_check(site: Site, visitor: Session, recipe_post: int, editor_link: str) -> str:
    _, decoy = site.php("/opt/wordpresshx/first-vertical-wordpress.php", "decoy", *DECOY_OPTION)
    require(decoy == dict([DECOY_OPTION]), f"unexpected decoy option: {decoy!r}")
    watched = (*OPTIONS, DECOY_OPTION[0], "blogname")
    # check_settings restored the defaults through options.php, which stored both options.
    _, before = site.php("/opt/wordpresshx/first-vertical-wordpress.php", "options", *watched)
    require(
        before == {OPTIONS[0]: DEFAULT_FOOTER, OPTIONS[1]: "1", DECOY_OPTION[0]: DECOY_OPTION[1], "blogname": SITE_NAME},
        f"unexpected options before removal: {before!r}",
    )
    _, removed = site.php("/opt/wordpresshx/plugin-zip-wordpress.php", "remove", PLUGIN, user="www-data")
    # deactivate_plugins and delete_plugins, as the Plugins screen's links do.
    require(
        removed
        == {
            "activeAfterDeactivate": False,
            "activeBefore": True,
            "canDeletePlugins": True,
            "deleted": True,
            "directoryExists": False,
            "error": None,
            "listed": False,
            "outputBytes": 0,
        },
        f"unexpected removal: {removed!r}",
    )
    # delete_plugins() runs uninstall_plugin(), which includes the plugin's
    # uninstall.php: both options of its settings are gone, and the option of
    # another plugin with the same prefix and WordPress's own are kept.
    _, after = site.php("/opt/wordpresshx/first-vertical-wordpress.php", "options", *watched)
    require(
        after == {OPTIONS[0]: None, OPTIONS[1]: None, DECOY_OPTION[0]: DECOY_OPTION[1], "blogname": SITE_NAME},
        f"deleting the plugin left or removed the wrong options: {after!r}",
    )
    # With the plugin gone, its route no longer exists, the title shows as
    # stored, and the block comment renders nothing (WordPress renders an
    # unregistered self-closing block as its empty inner HTML).
    status, body = visitor.rest("GET", "/recipe-cards/v1/convert/250")
    require((status, body) == (404, NO_ROUTE), f"the route survived removal: {status} {body!r}")
    status, post = visitor.rest("GET", f"/wp/v2/posts/{recipe_post}")
    require(status == 200 and post["title"]["rendered"] == RECIPE_TITLE, f"the title filter survived removal: {post.get('title')!r}")
    page = public_page(visitor, editor_link)
    require('class="recipe-card__dish"' not in page, "the block still renders after removal")
    return "deactivated-deleted-options-route-filter-block-gone"


def direct_php_requests(session: Session, package: Path) -> list[str]:
    """The plugin's PHP files whose URL answers anything but an empty page, as an anonymous visitor requests them.

    Every file below wp-content/plugins has a URL, and PHP runs it there
    without WordPress. A file that calls a WordPress function or loads another
    class then ends in a fatal error: status 500, a line in PHP's error log
    and, on a server that displays errors, the file's path.
    """
    with zipfile.ZipFile(package) as archive:
        names = [name for name in archive.namelist() if name.endswith(".php")]
    # The main file, the loader's files and the private Haxe classes are all in the ZIP.
    for name in (PLUGIN, f"{SLUG}/uninstall.php", *(f"{SLUG}/includes/{file}.php" for file in ("autoload", "register-adapters", "runtime"))):
        require(name in names, f"the ZIP has no {name}")
    require(any(name.endswith("/recipe/cards/Kitchen.php") for name in names), "the ZIP has no private class")
    answers = {name: session.request("GET", f"/wp-content/plugins/{name}") for name in names}
    return [name for name, answer in answers.items() if answer != (200, "", "")]


# A dish that an author sends as a block attribute: it closes the attribute and the element, and adds two of its own.
HOSTILE_DISH = '"><script>alert(1)</script><img src=x onerror=alert(2)>'
ESCAPED_DISH = "&quot;&gt;&lt;script&gt;alert(1)&lt;/script&gt;&lt;img src=x onerror=alert(2)&gt;"


def hostile_failures(site: Site, visitor: Session, admin: Session, package: Path) -> dict[str, str]:
    """Send hostile requests to the installed plugin; return what each one got, for those that got through.

    It leaves the settings at their defaults.
    """
    failures: dict[str, str] = {}

    direct = direct_php_requests(visitor, package)
    if direct:
        failures["direct-php-files"] = " ".join(direct)

    # The block editor's preview route renders a block with the attributes of the request, for any user who
    # may edit posts. An author may not post unfiltered HTML.
    author = Session(visitor.port, visitor.php_version)
    author.log_in(AUTHOR)
    preview = "/wp/v2/block-renderer/recipe-cards/recipe"
    answer = author.rest("POST", preview, {"context": "edit", "attributes": {"dish": HOSTILE_DISH, "minutes": 1}})
    rendered = (
        f'<article class="recipe-card wp-block-recipe-cards-recipe" data-dish="{ESCAPED_DISH}"><h2 class="recipe-card__dish">{ESCAPED_DISH}</h2>'
        f'<p class="recipe-card__time">Ready in 1 minute</p><p class="recipe-card__footer">{DEFAULT_FOOTER}</p></article>'
    )
    if answer != (200, {"rendered": rendered}):
        failures["block-attribute-markup"] = repr(answer)
    # The attribute types of block.json, which WordPress checks: an object for the Int.
    status, body = author.rest("POST", preview, {"context": "edit", "attributes": {"minutes": {"more": 1}}})
    if (status, body.get("code")) != (400, "rest_invalid_param"):
        failures["block-attribute-type"] = f"{status} {body!r}"

    # An administrator's own form, changed: a footer of a million characters, and two options of WordPress
    # that this settings page does not have.
    watched = (*OPTIONS, "default_role", "users_can_register")
    _, before = site.php("/opt/wordpresshx/first-vertical-wordpress.php", "options", *watched)
    require((before["default_role"], before["users_can_register"]) == ("subscriber", "0"), f"unexpected options: {before!r}")
    _, _, page = admin.request("GET", SETTINGS_PAGE)
    status, _, _ = save_settings(
        admin,
        nonce(page),
        [("recipe_cards_footer", "A" * 1_000_000), ("recipe_cards_show_time", "1"), ("default_role", "administrator"), ("users_can_register", "1")],
    )
    _, after = site.php("/opt/wordpresshx/first-vertical-wordpress.php", "options", *watched)
    # Kitchen.cleanFooter keeps 60 characters.
    if status != 302 or after["recipe_cards_footer"] != "A" * 60:
        failures["oversize-setting"] = f"{status}, {len(str(after['recipe_cards_footer']))} characters stored"
    if (after["default_role"], after["users_can_register"]) != ("subscriber", "0"):
        failures["undeclared-setting"] = f"{after['default_role']!r} {after['users_can_register']!r}"
    status, _, _ = save_settings(
        admin,
        nonce(page),
        [("recipe_cards_footer", DEFAULT_FOOTER), ("recipe_cards_show_time", "1"), ("default_role", "subscriber"), ("users_can_register", "0")],
    )
    require(status == 302, f"restoring the settings returned {status}")
    return failures


HOSTILE_CHECKS = ["block-attribute-markup", "block-attribute-type", "direct-php-files", "oversize-setting", "undeclared-setting"]


def check_hostile_requests(site: Site, visitor: Session, admin: Session, package: Path) -> list[str]:
    failures = hostile_failures(site, visitor, admin, package)
    require(failures == {}, f"hostile requests got through: {failures!r}")
    return HOSTILE_CHECKS


# (the end of the file's name in the ZIP, what the generated file has, what the weakened copy has there). Each
# text must be in the file, so a changed generator cannot turn a weakening into nothing.
WEAKENINGS = (
    # The files' URLs run them without WordPress.
    ("/includes/register-adapters.php", "if ( ! defined( 'ABSPATH' ) ) {\n\treturn;\n}\n", ""),
    ("/includes/runtime.php", "if ( ! defined( 'ABSPATH' ) ) {\n\treturn false;\n}\n", ""),
    ("/recipe/cards/Kitchen.php", "if (!\\defined('ABSPATH')) return;\n", ""),
    # The card prints the dish as it is, and block.json admits an object for the minutes.
    ("/10_RecipeCard.php", "\\esc_attr( $recipe['dish'] )", "$recipe['dish']"),
    ("/10_RecipeCard.php", "\\esc_html( $recipe['dish'] )", "$recipe['dish']"),
    ("/blocks/recipe/block.json", '"type":"integer"', '"type":["integer","object"]'),
    # The settings page saves the footer as it came, and two options that it does not own.
    ("/includes/PrivateBridge.php", "recipe\\cards\\Kitchen::cleanFooter( $value )", None),
    (
        "/includes/PrivateBridge.php",
        "\tpublic static function register_settings(): void {\n",
        "\tpublic static function register_settings(): void {\n"
        "\t\t\\register_setting( 'recipe-cards', 'default_role' );\n\t\t\\register_setting( 'recipe-cards', 'users_can_register' );\n",
    ),
)


def weakened_copy(package: Path, scratch: Path) -> Path:
    """The plugin's ZIP without the protections that hostile_failures asks for."""
    changed = scratch / "control-weakened.zip"
    applied = 0
    with zipfile.ZipFile(package) as source, zipfile.ZipFile(changed, "w") as target:
        for entry in source.infolist():
            content = source.read(entry).decode("utf-8")
            for name, original, weak in WEAKENINGS:
                if not entry.filename.endswith(name):
                    continue
                if weak is None:
                    # The whole call, which starts with the private runtime's prefix.
                    content, count = re.subn(r"\\wphx_internal\\[a-z0-9]+\\" + re.escape(original), "$value", content)
                else:
                    count = content.count(original)
                    content = content.replace(original, weak)
                require(count == 1, f"{entry.filename} holds {count} of {original!r}")
                applied += 1
            target.writestr(entry, content.encode())
    require(applied == len(WEAKENINGS), f"{applied} of {len(WEAKENINGS)} weakenings found their file")
    return changed


def prepare_site(site: Site) -> None:
    """Start and install the site, and check which PHP and WordPress run in it."""
    site.start()
    _, install = site.php("/opt/wordpresshx/install.php")
    require(install == {"freshInstall": True, "installed": True, "seed": "sdk-090"}, f"unexpected install: {install!r}")
    # health.php loads WordPress and reads PHP_VERSION and $wp_version.
    _, health = site.php("/opt/wordpresshx/health.php")
    require(
        (health["phpVersion"], health["wordpressVersion"]) == (site.php_version, "7.0"),
        f"the site is not WordPress 7.0 on PHP {site.php_version}: {health!r}",
    )
    for helper in ("scripts/scaffold/plugin-zip-wordpress.php", "compiler/wordpress/runtime/activate-plugin.php", "scripts/examples/first-vertical-wordpress.php"):
        site.copy(ROOT / helper, "/opt/wordpresshx/" + Path(helper).name)
    _, prepared = site.php("/opt/wordpresshx/first-vertical-wordpress.php", "prepare", *SUBSCRIBER)
    require(
        prepared == {"home": f"http://{HOST}", "subscriber": {"roles": ["subscriber"], "editPosts": False, "manageOptions": False}},
        f"unexpected site preparation: {prepared!r}",
    )


def use_over_http(site: Site, package: Path, wordpresshx_runtime: bool) -> tuple[Session, Session, dict[str, object]]:
    """Steps 1 and 2: install and activate the ZIP, then use the plugin over HTTP; return the visitor, the administrator and the results."""
    installed = install_and_activate(site, package, wordpresshx_runtime)
    port = site.port()
    visitor, admin, subscriber = (Session(port, site.php_version) for _ in range(3))
    admin.log_in(ADMIN)
    subscriber.log_in(SUBSCRIBER)
    sessions = {None: visitor, "admin": admin, "subscriber": subscriber}
    used = {
        "install": installed,
        "routes": check_routes(sessions),
        "wordpressApi": check_wordpress_api(site, sessions, NOT_FOUND if wordpresshx_runtime else TWIN_NOT_FOUND),
        "titles": check_title_filter(admin, visitor),
        "settings": check_settings(site, admin, subscriber, visitor),
    }
    if wordpresshx_runtime:
        used["hostileRequests"] = check_hostile_requests(site, visitor, admin, package)
    return visitor, admin, used


OFFLINE = ROOT / "scripts/examples/first-vertical-offline.php"


def require_no_php_errors(site: Site, when: str) -> None:
    errors = site.php_errors()
    require(errors == "", f"PHP {site.php_version} logged errors {when}:\n{errors}")


def check_php_floor(package: Path, scratch: Path) -> dict[str, object]:
    """Step 6: the same ZIP on the lowest PHP that its header accepts, with no PHP message or stray output."""
    site = Site(php_floor=True)
    try:
        prepare_site(site)
        site.run("exec", "--no-TTY", SERVICE, "mkdir", "-p", "/var/www/html/wp-content/mu-plugins")
        site.copy(OFFLINE, "/var/www/html/wp-content/mu-plugins/wordpresshx-offline.php")
        require_no_php_errors(site, "before the plugin was installed")
        visitor, admin, used = use_over_http(site, package, True)
        requires_php = used["install"]["requiresPhp"]
        require(
            site.php_version.startswith(f"{requires_php}."),
            f"the plugin's header says Requires PHP: {requires_php}, but this site runs {site.php_version}",
        )
        # The page whose card must be gone after removal; on PHP 8.4 the editor check publishes it.
        status, post = admin.rest("POST", "/wp/v2/posts", {"title": "Card", "status": "publish", "content": CARD_CONTENT})
        require(status == 201 and card(DEFAULT_FOOTER, True) in public_page(visitor, post["link"]), f"the card is not on its page: {status} {post!r}")
        removal = remove_and_check(site, visitor, used["titles"]["recipePost"], post["link"])
        require_no_php_errors(site, "while the plugin was installed, used and removed")
        controls = check_floor_controls(site, visitor, admin, package, scratch)
    except BaseException:
        # PHP's log often names the cause, and it goes away with the container.
        print("PHP's log on the PHP floor site when the check failed:", file=sys.stderr, flush=True)
        subprocess.run([*site.compose, "exec", "--no-TTY", SERVICE, "cat", PHP_ERROR_LOG], stdout=sys.stderr, check=False)
        raise
    finally:
        site.down()
    return {"phpVersion": site.php_version, "requiresPhp": requires_php, "routes": len(used["routes"]), "removal": removal, "failsOn": controls}


def failure_of(check: Callable[[], object]) -> str:
    """The message with which a check fails, or "" when it passes."""
    try:
        check()
    except SystemExit as failure:
        return str(failure)
    return ""


def check_floor_controls(site: Site, visitor: Session, admin: Session, package: Path, scratch: Path) -> list[str]:
    """Show that the PHP floor check and the hostile requests can fail.

    The first three controls are the same ZIP with one more line in the
    plugin's main file; the second and third line act only on a request, so
    the plugin installs and activates cleanly. The last is the same ZIP
    without its protections: every hostile request gets through.
    """

    def install(name: str, line: str) -> str:
        changed = scratch / f"control-{name}.zip"
        with zipfile.ZipFile(package) as source, zipfile.ZipFile(changed, "w") as target:
            for entry in source.infolist():
                content = source.read(entry)
                target.writestr(entry, content + f"\n{line}\n".encode() if entry.filename == PLUGIN else content)
        return failure_of(lambda: install_and_activate(site, changed, True))

    def remove() -> None:
        site.php("/opt/wordpresshx/plugin-zip-wordpress.php", "remove", PLUGIN, user="www-data")
        site.php_errors()

    # A union type is PHP 8 syntax: PHP 7.4 cannot parse the file, so activation ends with a fatal error.
    failure = install("php8-syntax", "function wordpresshx_control( int|string $value ) {}")
    errors = site.php_errors()
    require("activate-plugin.php" in failure and "PHP Parse error" in errors, f"PHP 8 syntax passed: {failure!r} {errors!r}")
    remove()

    # A notice in the page's footer is inside the HTML document, so only PHP's log tells that it is there.
    failure = install("notice", "add_action( 'wp_footer', static function () { $none = array(); $none['missing']; } );")
    require(failure == "", f"the control with a notice did not activate: {failure}")
    public_page(visitor, f"http://{HOST}/")
    failure = failure_of(lambda: require_no_php_errors(site, "in the control"))
    require("PHP Notice:  Undefined index: missing" in failure, f"a notice passed: {failure!r}")
    remove()

    failure = install("output", "if ( 'cli' !== \\PHP_SAPI ) { echo 'wordpresshx control'; }")
    require(failure == "", f"the control with stray output did not activate: {failure}")
    failure = failure_of(lambda: public_page(visitor, f"http://{HOST}/"))
    require("has output outside its HTML document: 'wordpresshx control" in failure, f"stray output passed: {failure!r}")
    remove()

    weakened = weakened_copy(package, scratch)
    install_and_activate(site, weakened, True)
    failures = hostile_failures(site, visitor, admin, weakened)
    require(sorted(failures) == HOSTILE_CHECKS, f"the weakened copy passed {sorted(set(HOSTILE_CHECKS) - set(failures))}: {failures!r}")
    # The loader fails with the runtime file it requires.
    direct = failures["direct-php-files"].split(" ")
    require(
        len(direct) == 4 and {name.rsplit("/", 1)[1] for name in direct} == {"Kitchen.php", "autoload.php", "register-adapters.php", "runtime.php"},
        f"other files of the weakened copy failed: {direct!r}",
    )
    require("<script>alert(1)</script>" in failures["block-attribute-markup"], f"the weakened card holds no script: {failures!r}")
    remove()
    return ["php8-syntax", "notice", "stray-output", "without-protections"]


def run(build: Callable[[Path], dict[str, object]], wordpresshx_runtime: bool) -> dict[str, object]:
    started = time.monotonic()
    seconds: dict[str, int] = {}

    def lap(phase: str) -> None:
        seconds[phase] = round(time.monotonic() - started) - sum(seconds.values())

    with tempfile.TemporaryDirectory(prefix="wordpresshx-first-vertical-wp-") as raw:
        scratch = Path(raw)
        built = build(scratch)
        if wordpresshx_runtime:
            # The ZIP that the site below installs holds no secret.
            subprocess.run([sys.executable, str(ROOT / "scripts/security/scan-built-zips.py"), str(built["package"])], check=True)
        lap("build")
        extraction = check_extraction(built["package"], scratch, wordpresshx_runtime)
        mo = make_german(scratch, extraction.pop("pot"), wordpresshx_runtime)
        lap("extraction")
        site = Site()
        try:
            prepare_site(site)
            lap("wordpressStart")
            visitor, admin, used = use_over_http(site, built["package"], wordpresshx_runtime)
            clients = {SLUG: call_client(site, built["project"], SLUG, admin)} if wordpresshx_runtime else {}
            lap("installAndHttp")
            editor = run_editor(site, scratch)
            run_playwright(site, scratch, "first-vertical-accessibility-playwright.mjs", "accessibility", ["haxe" if wordpresshx_runtime else "twin"])
            lap("editor")
            german = check_german(site, scratch, admin, visitor, mo, used["wordpressApi"]["latestRecipes"]["link"])
            lap("german")
            removal = remove_and_check(site, visitor, used["titles"]["recipePost"], editor["link"])
            lap("removal")
            namespace = check_namespace_variant(site, scratch, admin, built["namespaceVariant"], mo) if "namespaceVariant" in built else None
            lap("namespace")
            if wordpresshx_runtime:
                clients[rest_client.SLUG] = check_write_client(site, built["clientProject"], admin)
            lap("writeClient")
        finally:
            site.down()
        php_floor = check_php_floor(built["package"], scratch) if wordpresshx_runtime else None
        lap("phpFloor")
    return {
        "check": "wordpresshx-first-vertical-wordpress-v1",
        "build": built["summary"],
        "install": used["install"],
        "routes": used["routes"],
        "wordpressApi": used["wordpressApi"],
        "titleFilter": "labelled-in-rest-and-page",
        "settings": used["settings"],
        **({"hostileRequests": used["hostileRequests"]} if wordpresshx_runtime else {}),
        "editor": {"firstContent": editor["firstContent"], "secondContent": editor["secondContent"], "latestContent": editor["latestContent"]},
        "extraction": extraction,
        "german": german,
        "removal": removal,
        **({"namespaceVariant": namespace} if namespace else {}),
        **({"restClients": clients} if clients else {}),
        **({"phpFloor": php_floor} if php_floor else {}),
        "seconds": {**seconds, "total": round(time.monotonic() - started)},
        "outcome": "passed",
    }


def twin_package(package: Path) -> dict[str, object]:
    """A ZIP built outside wphx; the WordPress checks compare the installed files with it."""
    with zipfile.ZipFile(package) as archive:
        names = sorted(archive.namelist())
    return {"package": package, "summary": {"package": package.name, "files": names}}


def build_projects(cli: Path, scratch: Path) -> dict[str, object]:
    """Build and check the three projects at the same time: each has its own folder."""
    with ThreadPoolExecutor() as pool:
        recipe_cards = pool.submit(first_vertical_build.build, cli, scratch / "build")
        variant = pool.submit(first_vertical_build.build_namespace_variant, cli, scratch / "variant")
        client = pool.submit(rest_client.build, cli, scratch / "client")
        return {**recipe_cards.result(), "namespaceVariant": variant.result(), "clientProject": client.result()}


def main() -> None:
    if len(sys.argv) == 2:
        cli = Path(sys.argv[1])
        result = run(
            lambda scratch: build_projects(cli, scratch),
            wordpresshx_runtime=True,
        )
    elif len(sys.argv) == 3 and sys.argv[1] == "--twin":
        package = Path(sys.argv[2]).resolve()
        result = run(lambda scratch: twin_package(package), wordpresshx_runtime=False)
    elif len(sys.argv) == 3 and sys.argv[1] == "--php-floor":
        with tempfile.TemporaryDirectory(prefix="wordpresshx-first-vertical-floor-") as raw:
            result = check_php_floor(Path(sys.argv[2]).resolve(), Path(raw))
    else:
        raise SystemExit("usage: test-first-vertical.py <packages/cli/build/wphx.js> | --twin <recipe-cards.zip> | --php-floor <recipe-cards.zip>")
    print(json.dumps(result, sort_keys=True, separators=(",", ":")))


if __name__ == "__main__":
    main()
