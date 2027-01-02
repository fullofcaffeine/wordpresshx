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
2. over HTTP from this process, checks each part of the plugin: the Recipe
   post type and the Course taxonomy as core REST describes them, and an
   author's write of a recipe's fields through core REST; the three public
   REST routes and the one that corrects a recipe, with its permissions and
   bodies that it must refuse, the recipe card and the latest recipes block, after the
   helper has stored published recipes (one with a password), draft, pending,
   scheduled, private and trashed ones and a blog post, for a visitor, a
   subscriber, an author, an administrator, and the administrator's cookies
   without a REST nonce; the the_title filter on a recipe's REST title and
   public page; and the settings page for an administrator and a subscriber,
   including a save with a valid nonce and a refused forged nonce;
3. in Playwright (the pinned image of the blocks lane, with the Gutenberg
   build tooling's playwright package), writes a recipe in the block editor
   with its fields and its course, inserts a recipe card into a post through
   the block inserter, chooses the recipe from the list that the plugin's own
   route answers, corrects its cooking time in the card, publishes, reads the
   public pages, writes an ingredient, chooses another recipe for the card,
   undoes and redoes that with the editor's Undo and Redo buttons, saves,
   reloads the editor and reads the page again
   (first-vertical-playwright.mjs), with SCRIPT_DEBUG on so that React's
   development build reports its warnings, and no error or warning in the
   console;
   then inserts and uses both blocks with the keyboard alone, and runs
   axe-core on their edit views and public pages
   (first-vertical-accessibility-playwright.mjs);
   then, with the German translation installed where language packs go and
   the site language German, reads a card, a recipe's title and the settings
   page in German, with `<b>` and `&` of the translations shown as text and
   no `_doing_it_wrong` report (first-vertical-observer.php records them),
   so no translation loaded too early;
4. uploads the next version, 0.1.0, over the active plugin with the upload
   screen's own form and its link "Replace current with uploaded"
   (test-first-vertical-build.build_next_version: a field and a setting more,
   a block less), and then the old version over that one: the plugin stays
   active, its folder holds exactly the files of the uploaded ZIP, and the
   settings, a recipe, its card on a page and its route are as before; the new
   field and setting have their defaults, and what the new version stored
   stays when the old one is back;
   then deactivates and deletes the plugin as the Plugins screen does, and checks
   that its files, its two settings options, its routes and its block output
   are gone, while the recipes, with their fields and courses, the text of an
   ingredient in a post, an option of a
   plugin with the same option prefix (recipe_cards_pro_license) and the site
   title are kept;
5. installs a second build whose card block is named acme-kitchen/card
   (test-first-vertical-build.build_namespace_variant,
   which checks that its block.json still names the slug recipe-cards as its
   textdomain) and reads its edit view in German in Playwright: WordPress
   gives the block's editor script the translations of that textdomain. The
   kept recipes are there again, with the same fields;
6. starts a second fresh site, WordPress 7.0 on PHP
   7.4 (docker/wordpress/php-floor.Dockerfile), the lowest PHP that the
   plugin's header accepts, and runs steps 1, 2 and 4 there on the same ZIP.
   Every HTTP answer must come from PHP 7.4.33, and PHP must log no error,
   warning, notice or deprecation. Three changed copies of the ZIP then show
   that the check fails on PHP 8 syntax, on a notice and on stray output. The
   editor (step 3) and the German translation are not repeated.

A Node script also calls the plugin's REST routes through
the client package that the build wrote (first-vertical-client.mjs), as a
visitor and with the administrator's cookies and REST nonce: after step 2 the
routes of Recipe Cards, and after step 5 those of the plugin of
test-rest-client.py, which takes a write, query values and a path with
slashes. For that plugin, workshop-desk-rest-cases.json lists requests with
their answers (Int limits, text, a closed set, null, and the statuses 400,
401, 403 and 404), and this script sends the same ones without the client.

Step 2 also sends hostile requests, in both PHP versions: the URL of every PHP
file of the plugin, a recipe whose name is markup and a mistyped block
attribute to the block editor's preview route, and a changed settings form. Step 6 ends
with a copy of the ZIP without its protections, where each of them gets
through.

`--php-floor <recipe-cards.zip>` runs step 6 alone on a ZIP that wphx built.

`--current-wordpress <wphx.js>` runs steps 0 to 5 on the current WordPress
release (the wordpressCurrentPhp84 image) in place of 7.0, with the same ZIP
and the same expected values, and leaves out step 6. It also runs Plugin
Check on the private build and on a second build for the plugin directory.

Every expected status, JSON body and HTML fragment is written by hand from the
example's source and WordPress 7.0 behavior, named next to each value.
"""

from __future__ import annotations

import hashlib
import html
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
CURRENT_COMPOSE_FILE = ROOT / "docker/wordpress/compose.current.yml"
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
)

POST_TYPE = "recipe_cards_recipe"
TAXONOMY = "recipe_cards_course"
# The recipe that check_titles writes through core REST, and that the cards of the later steps show.
DISH = "Lemon pancakes"
# An ingredient block as the editor stores it (IngredientViews.save), which first-vertical-playwright.mjs also checks.
INGREDIENT = (
    '<!-- wp:recipe-cards/ingredient {"grams":250,"name":"flour"} -->\n'
    '<p class="wp-block-recipe-cards-ingredient">250 g flour (9 oz)</p>\n'
    "<!-- /wp:recipe-cards/ingredient -->"
)
# Kitchen.labelRecipe: the name, then the cooking time.
LABELLED_DISH = "Lemon pancakes (35 min)"

# options.php trims the submitted text, then Kitchen.cleanFooter keeps the
# first 60 characters and trims again. esc_attr and esc_html write & as &amp;.
SUBMITTED_FOOTER = "  Made in the Recipe Cards test kitchen & lab, with flour, butter, eggs and lemons  "
STORED_FOOTER = "Made in the Recipe Cards test kitchen & lab, with flour, but"
ESCAPED_FOOTER = "Made in the Recipe Cards test kitchen &amp; lab, with flour, but"
# The defaults that CardSettings declares.
DEFAULT_FOOTER = "Cooked with Recipe Cards"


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


def recipe_link(slug: str) -> str:
    """get_permalink of a published recipe on a site with plain permalinks: the post type's name is its query variable."""
    return f"http://{HOST}/?{POST_TYPE}={slug}"


def card_content(recipe: int) -> str:
    return f'<!-- wp:recipe-cards/card {{"recipe":{recipe}}} /-->'


def card(escaped_footer: str, show_time: bool) -> str:
    """RecipeCard.render (markup/RecipeCard.hx) for the recipe of check_titles: its course, the cooking time while it is shown, and the footer unless empty.

    The root's class is followed by the generated class, as get_block_wrapper_attributes() merges a
    render.php's own class for a block that sets no other supports.
    """
    return (
        '<article class="recipe-card wp-block-recipe-cards-card">'
        f'<h2 class="recipe-card__dish"><a href="{recipe_link("lemon-pancakes")}">{DISH}</a></h2>'
        '<p class="recipe-card__courses">Dessert</p>'
        + ('<p class="recipe-card__time">Ready in 35 minutes</p>' if show_time else "")
        + '<p class="recipe-card__servings">Serves 2 people</p>'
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
    """A fresh WordPress/MariaDB site from the repository's pinned images: WordPress 7.0 on PHP 8.4 or on the PHP floor, 7.4, or the current release."""

    def __init__(self, php_floor: bool = False, current: bool = False) -> None:
        self.current = current
        # The image with WordPress's files, and, on the PHP floor, the one whose PHP runs them.
        wordpress = "wordpressCurrentPhp84" if current else "wordpress70Php84"
        self.images = [wordpress, *(["wordpressPhp74Apache"] if php_floor else [])]
        self.wordpress_version = IMAGES[wordpress]["expectedWordPressVersion"]
        self.php_version = IMAGES[self.images[-1]]["observedPhpVersion"]
        self.project = f"wordpresshx-first-vertical-{os.getpid()}"
        files = [COMPOSE_FILE, *([PHP_FLOOR_COMPOSE_FILE] if php_floor else []), *([CURRENT_COMPOSE_FILE] if current else [])]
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
        for image in ("mariadb", *self.images):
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

    def request(self, method: str, target: str, form: list[tuple[str, str]] | None = None, body: object = None, prints_notice: bool = False, upload: tuple[str, Path] | None = None) -> tuple[int, str, str]:
        """Send a form, a JSON body, or a form with a file: `upload` is the name of its field and the file."""
        connection = http.client.HTTPConnection("127.0.0.1", self.port, timeout=60)
        headers = {"Host": HOST}
        if self.cookies:
            headers["Cookie"] = "; ".join(f"{name}={value}" for name, value in self.cookies.items())
        data = None
        if upload is not None:
            boundary = "wordpresshx-form-part"
            field, file = upload
            parts = [f'Content-Disposition: form-data; name="{name}"\r\n\r\n{value}'.encode() for name, value in form or []]
            parts.append(f'Content-Disposition: form-data; name="{field}"; filename="{file.name}"\r\nContent-Type: application/zip\r\n\r\n'.encode() + file.read_bytes())
            data = b"".join(f"--{boundary}\r\n".encode() + part + b"\r\n" for part in parts) + f"--{boundary}--\r\n".encode()
            headers["Content-Type"] = f"multipart/form-data; boundary={boundary}"
        elif form is not None:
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

    def rest(self, method: str, route: str, body: object = None, query: str = "") -> tuple[int, object]:
        """Call a REST route; `query` holds its query parameters, such as "course=dessert"."""
        status, _, content = self.request(method, "/?rest_route=" + urllib.parse.quote(route, safe="/") + (f"&{query}" if query else ""), body=body)
        try:
            # json.loads would accept stray white space around the answer.
            if content != content.strip():
                raise ValueError
            return status, json.loads(content)
        except ValueError:
            raise SystemExit(f"{method} {route} answered {status} with something other than JSON alone:\n{content[:2000]!r}") from None


def package_files(package: Path, slug: str = SLUG) -> dict[str, str]:
    """The SHA-256 of each file in the ZIP, by its path in the plugin's folder."""
    with zipfile.ZipFile(package) as archive:
        return {name.removeprefix(f"{slug}/"): hashlib.sha256(archive.read(name)).hexdigest() for name in archive.namelist() if not name.endswith("/")}


def install_and_activate(site: Site, package: Path) -> dict[str, object]:
    files = package_files(package)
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
        and activation.get("booted") is True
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
# Kitchen.recipe returns null for an ID that Posts.find does not give, and the
# generated adapter answers 404 wordpresshx_not_found.
NOT_FOUND = {"code": "wordpresshx_not_found", "message": "Not found.", "data": {"status": 404}}
# The oldest published recipe but one, as a user with unfiltered_html may store it: markup and an event handler in a name.
HOSTILE_NAME = '<script>alert("latest")</script> & <img src=x onerror=alert(1)>'
ESCAPED_HOSTILE_NAME = "&lt;script&gt;alert(&quot;latest&quot;)&lt;/script&gt; &amp; &lt;img src=x onerror=alert(1)&gt;"

# The published recipes that first-vertical-wordpress.php stores, newest
# first, with KSES off, so the names are stored as written: (key, name as
# stored, name through esc_html, slug, minutes, servings, vegetarian, courses).
# Recipe's initializers give 30 minutes, 4 servings and not vegetarian to a
# recipe without stored fields. The slug is sanitize_title of the name, which
# drops tags and punctuation. WordPress filters a term's name with KSES, which
# stores & as &amp;, and gives a post's terms by name.
PUBLISHED = (
    ("lemon", 'Lemon <em>pancakes</em> & "syrup"', "Lemon &lt;em&gt;pancakes&lt;/em&gt; &amp; &quot;syrup&quot;", "lemon-pancakes-syrup", 35, 4, True, "Breakfast &amp; brunch, Dessert"),
    ("syrup", "Syrup, three ways", "Syrup, three ways", "syrup-three-ways", 1, 1, True, ""),
    ("crepes", "Crepes without a pan", "Crepes without a pan", "crepes-without-a-pan", 30, 4, False, ""),
    ("waffles", "Waffles for two", "Waffles for two", "waffles-for-two", 25, 2, False, "Breakfast &amp; brunch"),
    ("pancakes", "Pancake basics", "Pancake basics", "pancake-basics", 20, 4, False, ""),
    ("hostile", HOSTILE_NAME, ESCAPED_HOSTILE_NAME, "alertlatest", 30, 4, False, ""),
    # Published with a password: WordPress lists it with its name.
    ("protected", "Secret soup", "Secret soup", "secret-soup", 30, 4, False, ""),
)


def facts(post_id: int, dish: str, link: str, minutes: int = 30, servings: int = 4, vegetarian: bool = False, courses: str = "") -> dict[str, object]:
    """A RecipeFacts as a route answers it."""
    return {"id": post_id, "dish": dish, "link": link, "courses": courses, "minutes": minutes, "servings": servings, "vegetarian": vegetarian}


def check_corrections(site: Site, users: dict[str | None, Session], ids: dict[str, object]) -> dict[str, object]:
    """Kitchen.correct, PATCH /recipes/<id>: who may correct which recipe, what is stored, and what is refused.

    UserCan(EditPosts) asks before the handler runs; Posts.update then asks for
    the right to edit this recipe, and a refusal is the route's own 404.
    """
    lemon, bread = ids["published"]["lemon"], ids["authorDraft"]

    def correct(who: str | None, post_id: int, body: object) -> tuple[int, object]:
        return users[who].rest("PATCH", f"/recipe-cards/v1/recipes/{post_id}", body)

    def stored(post_id: int) -> object:
        # PHP writes an empty array as [].
        return site.php("/opt/wordpresshx/first-vertical-wordpress.php", "stored", str(post_id))[1]["meta"] or {}

    # What the helper stored: only the fields that it was given have a row.
    lemon_row = {"_recipe_cards_minutes": ["35"], "_recipe_cards_vegetarian": ["1"]}
    require(stored(lemon) == lemon_row and stored(bread) == {}, f"the helper stored {stored(lemon)!r} and {stored(bread)!r}")
    # WordPress asks for the capability first, so nobody without it learns which recipes exist.
    for who, status in ((None, 401), ("admin-no-nonce", 401), ("subscriber", 403)):
        for post_id in (lemon, 999999):
            answer = correct(who, post_id, {"minutes": 5})
            require(answer == (status, {**FORBIDDEN, "data": {"status": status}}), f"{who or 'visitor'} PATCH /recipes/{post_id}: {answer!r}")
    # An author writes posts, but may not edit a recipe of somebody else, published or not. Nobody corrects a
    # trashed recipe, a blog post, a page or an ID that is no post.
    for who, post_ids in (
        ("author", (lemon, ids["staffDraft"], ids["private"])),
        ("admin", (ids["trashed"], ids["blogPost"], ids["page"], 0, 999999)),
    ):
        for post_id in post_ids:
            answer = correct(who, post_id, {"minutes": 5})
            require(answer == (404, NOT_FOUND), f"{who} PATCH /recipes/{post_id}: {answer!r}")
    # A body of another shape changes nothing: a field of another type, an Int beyond 32 bits, and a field that
    # Correction does not declare, such as the name, also beside a good one.
    bad_fields = (
        {"minutes": "40"}, {"minutes": 40.5}, {"minutes": 2147483648}, {"minutes": True}, {"minutes": [40]}, {"vegetarian": "yes"}, {"vegetarian": 1},
        {"dish": "Hacked"}, {"minutes": 40, "status": "trash"}, {"minutes": 40, "meta": {"_edit_lock": "1"}},
    )
    for body in bad_fields:
        status, answer = correct("admin", lemon, body)
        named = next(name for name in body if name != "minutes" or len(body) == 1)
        require(
            (status, answer.get("code"), answer.get("message")) == (400, "rest_invalid_param", f"Invalid parameter(s): {named}"),
            f"admin PATCH with {body!r}: {status} {answer!r}",
        )
    for body in ([], [40], None):
        status, answer = correct("admin", lemon, body)
        require((status, answer.get("code")) == (400, "rest_invalid_json"), f"admin PATCH with {body!r}: {status} {answer!r}")
    # The ID of the path decides, not one in the body or the query.
    status, answer = users["admin"].rest("PATCH", f"/recipe-cards/v1/recipes/{lemon}", {"id": bread, "minutes": 40})
    require((status, answer.get("code")) == (400, "rest_invalid_param"), f"admin PATCH with an ID in the body: {status} {answer!r}")
    # Another method has no route.
    answer = users["admin"].rest("POST", f"/recipe-cards/v1/recipes/{lemon}", {"minutes": 40})
    require(answer == (404, NO_ROUTE), f"admin POST /recipes/{lemon}: {answer!r}")
    require(stored(lemon) == lemon_row and stored(bread) == {}, f"a refused correction changed {stored(lemon)!r} or {stored(bread)!r}")

    # A field that is left out, or null, keeps its value, and Kitchen.atLeastOne raises a number below 1.
    link = recipe_link("lemon-pancakes-syrup")
    dish, courses = PUBLISHED[0][1], PUBLISHED[0][-1]
    draft_link = f"http://{HOST}/?post_type={POST_TYPE}&p={bread}"
    for who, post_id, body, expected in (
        ("admin", lemon, {"minutes": 40}, facts(lemon, dish, link, 40, 4, True, courses)),
        ("admin", lemon, {"servings": 6, "vegetarian": False, "minutes": None}, facts(lemon, dish, link, 40, 6, False, courses)),
        ("admin", lemon, {"minutes": -5}, facts(lemon, dish, link, 1, 6, False, courses)),
        ("admin", lemon, {}, facts(lemon, dish, link, 1, 6, False, courses)),
        ("author", bread, {"minutes": 90}, facts(bread, "Draft: author's bread", draft_link, 90)),
    ):
        answer = correct(who, post_id, body)
        require(answer == (200, expected), f"{who} PATCH /recipes/{post_id} with {body!r}: {answer!r}")
    lemon_changed = {"_recipe_cards_minutes": ["1"], "_recipe_cards_servings": ["6"], "_recipe_cards_vegetarian": ["0"]}
    require(stored(lemon) == lemon_changed and stored(bread) == {"_recipe_cards_minutes": ["90"]}, f"the corrections are stored as {stored(lemon)!r} and {stored(bread)!r}")
    # Everybody reads the corrected recipe, and the other fields of the post are as they were.
    answer = users[None].rest("GET", f"/recipe-cards/v1/recipes/{lemon}")
    require(answer == (200, facts(lemon, dish, link, 1, 6, False, courses)), f"the visitor reads the corrected recipe as {answer!r}")
    # As before, for the steps that follow.
    answer = correct("admin", lemon, {"minutes": 35, "servings": 4, "vegetarian": True})
    require(answer == (200, facts(lemon, dish, link, 35, 4, True, courses)), f"restoring the recipe: {answer!r}")
    return {"refusedBodies": len(bad_fields) + 4}


def check_model(sessions: dict[str | None, Session], ids: dict[str, object]) -> dict[str, object]:
    """The post type and the taxonomy, as core REST describes them to the block editor, and what an author may save."""
    admin = sessions["admin"]
    status, post_type = admin.rest("GET", f"/wp/v2/types/{POST_TYPE}", query="context=edit")
    require(
        status == 200
        and {name: post_type.get(name) for name in ("name", "slug", "hierarchical", "has_archive", "icon", "rest_base", "taxonomies")}
        == {
            "name": "Recipes",
            "slug": POST_TYPE,
            "hierarchical": False,
            "has_archive": True,
            "icon": "dashicons-carrot",
            "rest_base": POST_TYPE,
            "taxonomies": [TAXONOMY],
        }
        and {name for name, on in post_type["supports"].items() if on} == {"title", "editor", "excerpt", "thumbnail", "custom-fields", "autosave"},
        f"core REST describes the post type as {status} {post_type!r}",
    )
    status, taxonomy = admin.rest("GET", f"/wp/v2/taxonomies/{TAXONOMY}", query="context=edit")
    require(
        status == 200 and (taxonomy["name"], taxonomy["hierarchical"], taxonomy["types"]) == ("Courses", True, [POST_TYPE]),
        f"core REST describes the taxonomy as {status} {taxonomy!r}",
    )
    # An author's own draft. Kitchen.atLeastOne raises both numbers to 1; a text is no integer.
    author = sessions["author"]
    draft = f"/wp/v2/{POST_TYPE}/{ids['authorDraft']}"
    status, saved = author.rest("POST", draft, {"meta": {"_recipe_cards_minutes": 0, "_recipe_cards_servings": -3}})
    require(
        status == 200 and saved["meta"] == {"_recipe_cards_minutes": 1, "_recipe_cards_servings": 1, "_recipe_cards_vegetarian": False},
        f"the author's fields were saved as {status} {saved!r}",
    )
    status, refused = author.rest("POST", draft, {"meta": {"_recipe_cards_minutes": "soon"}})
    require((status, refused.get("code")) == (400, "rest_invalid_type"), f"a text for the minutes answered {status} {refused!r}")
    # The visitor and the subscriber may read the published recipes, and save nothing.
    for who, expected in ((None, 401), ("subscriber", 403)):
        status, refused = sessions[who].rest("POST", f"/wp/v2/{POST_TYPE}/{ids['published']['lemon']}", {"meta": {"_recipe_cards_minutes": 5}})
        require((status, refused.get("code")) == (expected, "rest_cannot_edit"), f"{who or 'visitor'} saving a recipe: {status} {refused!r}")
    # WordPress's own pages: the archive has every published recipe, and the page of a course only its own.
    visitor = sessions[None]
    for page, there, missing in (
        (f"http://{HOST}/?post_type={POST_TYPE}", ("Waffles for two", "Pancake basics"), ("Draft: author's bread",)),
        (f"http://{HOST}/?{TAXONOMY}=breakfast-brunch", ("Waffles for two",), ("Pancake basics",)),
    ):
        content = public_page(visitor, page)
        require(all(name in content for name in there) and not any(name in content for name in missing), f"{page} lists other recipes")
    return {"postType": POST_TYPE, "taxonomy": TAXONOMY}


def check_recipes(site: Site, sessions: dict[str | None, Session]) -> dict[str, object]:
    """Kitchen.recipes and Kitchen.recipe over HTTP, and the two blocks on public pages, against stored recipes.

    Besides the visitor, the subscriber and the administrator, it uses an
    author, who owns a draft, and the administrator's cookies without a REST
    nonce, which WordPress treats as a visitor (rest_cookie_check_errors).
    """
    _, ids = site.php("/opt/wordpresshx/first-vertical-wordpress.php", "recipes", *AUTHOR)
    require(ids["names"] == {key: name for key, name, *_ in PUBLISHED}, f"the helper stored other names: {ids['names']!r}")
    require(ids["author"] == {"roles": ["author"], "editPosts": True, "editOthersPosts": False}, f"unexpected author: {ids['author']!r}")
    # The kinds of post that a visitor must never get, as WordPress stored them.
    require(
        ids["stored"]
        == {
            "authorDraft": f"{POST_TYPE}/draft",
            "staffDraft": f"{POST_TYPE}/draft",
            "pending": f"{POST_TYPE}/pending",
            "future": f"{POST_TYPE}/future",
            "private": f"{POST_TYPE}/private",
            "trashed": f"{POST_TYPE}/trash",
            "blogPost": "post/publish",
            "page": "page/publish",
        },
        f"the helper stored other posts: {ids['stored']!r}",
    )
    author = Session(sessions[None].port, sessions[None].php_version)
    author.log_in(AUTHOR)
    no_nonce = Session(sessions[None].port, sessions[None].php_version)
    no_nonce.cookies = dict(sessions["admin"].cookies)
    users = {**sessions, "author": author, "admin-no-nonce": no_nonce}

    published = {
        key: facts(ids["published"][key], name, recipe_link(slug), minutes, servings, vegetarian, courses)
        for key, name, _, slug, minutes, servings, vegetarian, courses in PUBLISHED
    }
    # Posts.list with orderBy Title: by name, < before the letters. Only published recipes, for every user.
    by_name = ("hostile", "crepes", "lemon", "pancakes", "protected", "syrup", "waffles")
    lists = {
        "": by_name,
        "course=breakfast-brunch": ("lemon", "waffles"),
        "course=dessert": ("lemon",),
        # An empty value, as a form's "All" sends it, is no filter; a course that does not exist has no recipes.
        "course=": by_name,
        "course=soup": (),
    }
    for who, session in users.items():
        for query, keys in lists.items():
            answer = session.rest("GET", "/recipe-cards/v1/recipes", query=query)
            require(answer == (200, [published[key] for key in keys]), f"{who or 'visitor'} GET /recipes?{query}: {answer!r}")

    # Posts.find(Recipe, id): a published recipe for everyone; another one only for a user that read_post
    # allows: the administrator, and the author for their own draft. A trashed recipe, a blog post, a page and
    # an ID that is no post answer 404 for the administrator too. get_permalink gives a post that has no address
    # yet the plain form with its ID.
    def unpublished(key: str, dish: str) -> dict[str, object]:
        return facts(ids[key], dish, f"http://{HOST}/?post_type={POST_TYPE}&p={ids[key]}")

    visible: list[tuple[dict[str, object], tuple[str | None, ...]]] = [
        *((recipe, tuple(users)) for recipe in published.values()),
        (unpublished("authorDraft", "Draft: author's bread"), ("author", "admin")),
        (unpublished("staffDraft", "Draft: staff menu"), ("admin",)),
        (unpublished("pending", "Pending: chef review"), ("admin",)),
        (unpublished("future", "Scheduled: spring menu"), ("admin",)),
        (facts(ids["private"], "Private: family recipe", recipe_link("private-family-recipe")), ("admin",)),
    ]
    observed = 0
    for who, session in users.items():
        expected = {recipe["id"]: ((200, recipe) if who in readers else (404, NOT_FOUND)) for recipe, readers in visible}
        for post_id in (ids["trashed"], ids["blogPost"], ids["page"], 0, 999999):
            expected[post_id] = (404, NOT_FOUND)
        for post_id, expected_answer in expected.items():
            answer = session.rest("GET", f"/recipe-cards/v1/recipes/{post_id}")
            require(answer == expected_answer, f"{who or 'visitor'} GET /recipes/{post_id}: {answer!r}")
            observed += 1
    corrections = check_corrections(site, users, ids)
    model = check_model(users, ids)
    blocks = check_blocks(users, ids)
    return {"lists": len(users) * len(lists), "lookups": observed, "corrections": corrections, "model": model, "blocks": blocks, "ids": ids}


def latest_recipes(items: list[tuple[str, str, int]], show_time: bool = True) -> str:
    """The latest recipes block (markup/LatestRecipesList.hx) for these (already escaped name, slug, minutes).

    The root's class is followed by the generated class: get_block_wrapper_attributes() puts the
    render function's own class first and the classes of core's block supports after it.
    """
    listed = "".join(
        f'<li class="latest-recipes__item"><a href="{recipe_link(slug)}">{name}</a>'
        + (f' <span class="latest-recipes__time">{minutes} min</span>' if show_time else "")
        + "</li>"
        for name, slug, minutes in items
    )
    return (
        '<section class="latest-recipes wp-block-recipe-cards-latest-recipes"><h2 class="latest-recipes__title">Latest recipes</h2>'
        f'<ul class="latest-recipes__list">{listed}</ul></section>'
    )


def check_blocks(users: dict[str | None, Session], ids: dict[str, object]) -> dict[str, object]:
    """Both blocks on public pages, whose loaders read Posts.list: every user, the administrator too, sees only published recipes.

    The names are the raw stored ones, escaped as text.
    """
    admin = users["admin"]
    items = [(escaped, slug, minutes) for _, _, escaped, slug, minutes, *_ in PUBLISHED]
    list_pages = {
        # The default count, 3.
        "default": ("<!-- wp:recipe-cards/latest-recipes /-->", items[:3]),
        # More than there are: all seven, the hostile and the protected name last.
        "ten": ('<!-- wp:recipe-cards/latest-recipes {"count":10} /-->', items),
        # Posts.list reads at least one post.
        "zero": ('<!-- wp:recipe-cards/latest-recipes {"count":0} /-->', items[:1]),
        # An additional CSS class, which WordPress gives every block (supports.customClassName),
        # reaches the server-rendered wrapper element.
        "compact": ('<!-- wp:recipe-cards/latest-recipes {"className":"is-compact"} /-->', items[:3]),
    }
    # A card for each kind of post that it must not show, then no choice, then an ID that is no post.
    hidden = [ids[key] for key in ("authorDraft", "staffDraft", "pending", "future", "private", "trashed", "blogPost", "page")] + [0, 999999]
    contents = {name: content for name, (content, _) in list_pages.items()}
    contents["cards"] = "".join(card_content(post_id) for post_id in (*hidden, ids["published"]["hostile"], ids["published"]["syrup"]))
    links: dict[str, str] = {}
    for name, content in contents.items():
        status, created = admin.rest("POST", "/wp/v2/pages", {"title": f"Blocks {name}", "status": "publish", "content": content})
        require(status == 201, f"creating the page {name}: {status} {created!r}")
        links[name] = created["link"]
    # RecipeCard.render: a recipe of no course has no line for it, and one minute and one person are singular.
    shown_cards = [
        '<article class="recipe-card wp-block-recipe-cards-card">'
        f'<h2 class="recipe-card__dish"><a href="{recipe_link("alertlatest")}">{ESCAPED_HOSTILE_NAME}</a></h2>'
        '<p class="recipe-card__time">Ready in 30 minutes</p><p class="recipe-card__servings">Serves 4 people</p>'
        f'<p class="recipe-card__footer">{DEFAULT_FOOTER}</p></article>',
        '<article class="recipe-card wp-block-recipe-cards-card">'
        f'<h2 class="recipe-card__dish"><a href="{recipe_link("syrup-three-ways")}">Syrup, three ways</a></h2>'
        '<p class="recipe-card__time">Ready in 1 minute</p><p class="recipe-card__servings">Serves 1 person</p><p class="recipe-card__tag">Vegetarian</p>'
        f'<p class="recipe-card__footer">{DEFAULT_FOOTER}</p></article>',
    ]
    for who, session in users.items():
        for name, (_, listed) in list_pages.items():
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
            require(sections == [latest_recipes(listed)], f"{who or 'visitor'} latest recipes page {name}: {sections!r}")
            require("<script>alert(" not in page and "<img src=x" not in page, f"{who or 'visitor'} page {name} shows the hostile name as markup")
        page = public_page(session, links["cards"])
        cards = re.findall(r'<article class="recipe-card[ "].*?</article>', page, re.S)
        require(cards == shown_cards, f"{who or 'visitor'} page with cards: {cards!r}")
        require("<script>alert(" not in page and "<img src=x" not in page, f"{who or 'visitor'} card shows the hostile name as markup")
    return {"pages": len(contents), "users": len(users), "hiddenCards": len(hidden), "link": links["ten"]}


def public_page(session: Session, link: str) -> str:
    parsed = urllib.parse.urlsplit(link)
    require(parsed.netloc == HOST, f"unexpected post link {link}")
    status, _, content = session.request("GET", parsed.path + ("?" + parsed.query if parsed.query else ""))
    require(status == 200, f"public page {link} returned {status}")
    return content


def check_titles(admin: Session, visitor: Session, dessert: int) -> dict[str, object]:
    """Kitchen.labelRecipe on the_title: the stored name stays as written, and WordPress shows it with the cooking time. Other titles stay as they are."""
    paragraph = "<!-- wp:paragraph --><p>Whisk, rest, fry.</p><!-- /wp:paragraph -->"
    meta = {"_recipe_cards_minutes": 35, "_recipe_cards_servings": 2, "_recipe_cards_vegetarian": True}
    created = {}
    for name, route, fields, shown in (
        ("recipe", POST_TYPE, {"title": DISH, "meta": meta, TAXONOMY: [dessert]}, LABELLED_DISH),
        ("post", "posts", {"title": "Pancake tips"}, "Pancake tips"),
    ):
        status, post = admin.rest("POST", f"/wp/v2/{route}", {**fields, "status": "publish", "content": paragraph})
        require(status == 201 and post["title"] == {"raw": fields["title"], "rendered": shown}, f"creating the {name}: {status} {post!r}")
        status, public = visitor.rest("GET", f"/wp/v2/{route}/{post['id']}")
        require(status == 200 and public["title"]["rendered"] == shown, f"REST title of the {name}: {public.get('title')!r}")
        require(shown in public_page(visitor, post["link"]).split("<body", 1)[1], f"the public page of the {name} does not show {shown!r}")
        created[name] = post
    require(created["recipe"]["link"] == recipe_link("lemon-pancakes"), f"unexpected link {created['recipe']['link']!r}")
    require(" min)" not in public_page(visitor, created["post"]["link"]), "the blog post's title has a cooking time")
    return {"recipe": created["recipe"]["id"]}


def nonce(page: str) -> str:
    match = re.search(r'name="_wpnonce" value="([0-9a-f]+)"', page)
    require(match is not None, "the form has no nonce field")
    return match.group(1)


def save_settings(session: Session, page_nonce: str, fields: list[tuple[str, str]]) -> tuple[int, str, str]:
    return session.request(
        "POST",
        "/wp-admin/options.php",
        [("option_page", SLUG), ("action", "update"), ("_wpnonce", page_nonce), ("_wp_http_referer", SETTINGS_PAGE), *fields, ("submit", "Save Changes")],
    )


def check_settings(site: Site, admin: Session, subscriber: Session, visitor: Session, recipe: int) -> list[str]:
    """The Settings > Recipe Cards page, from WordPress 7.0's Settings API and options.php behavior, and its readers."""

    def stored() -> object:
        return site.php("/opt/wordpresshx/first-vertical-wordpress.php", "options", *OPTIONS)[1]

    # A published post with a recipe card and a list, whose public page the settings change.
    content = card_content(recipe) + '<!-- wp:recipe-cards/latest-recipes {"count":1} /-->'
    status, post = admin.rest("POST", "/wp/v2/posts", {"title": "Card settings", "status": "publish", "content": content})
    require(status == 201, f"creating the card post: {status} {post!r}")

    def require_shown(escaped_footer: str, show_time: bool, when: str) -> None:
        """The card, the list and the recipe's title in public follow the settings."""
        page = public_page(visitor, post["link"])
        require(card(escaped_footer, show_time) in page, f"{when}, the card differs: {re.findall('<article.*?</article>', page, re.S)!r}")
        require(latest_recipes([(DISH, "lemon-pancakes", 35)], show_time) in page, f"{when}, the list differs")
        status, public = visitor.rest("GET", f"/wp/v2/{POST_TYPE}/{recipe}")
        title = LABELLED_DISH if show_time else DISH
        require(status == 200 and public["title"]["rendered"] == title, f"{when}, the title is {public.get('title')!r}")

    # Before anything is saved, the blocks, the title, the page and its fields
    # show the declared defaults: the default footer and the cooking time.
    require_shown(DEFAULT_FOOTER, True, "before saving")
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
    # The public card shows the saved footer, escaped, and nothing shows the cooking time.
    require_shown(ESCAPED_FOOTER, False, "after saving")

    # Ticking the box again shows the cooking time again.
    status, location, _ = save_settings(admin, nonce(page), [("recipe_cards_footer", STORED_FOOTER), ("recipe_cards_show_time", "1")])
    require(status == 302, f"second save returned {status} {location}")
    require(stored() == {"recipe_cards_footer": STORED_FOOTER, "recipe_cards_show_time": "1"}, f"second save stored {stored()!r}")
    require_shown(ESCAPED_FOOTER, True, "after ticking the box")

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
    require_shown(DEFAULT_FOOTER, True, "after restoring the defaults")
    return [
        "blocks-title-page-and-fields-show-defaults",
        "valid-nonce-saves-sanitized-values-intro-follows",
        "card-shows-saved-footer-escaped",
        "card-list-and-title-follow-the-time-setting",
        "forged-nonce-refused",
        "subscriber-refused-page",
        "subscriber-refused-options-php",
    ]


# WP-CLI from the repository's image lock, for `wp i18n make-pot` and `make-mo`.
wp_i18n = import_module("wp_i18n")
GERMAN_PO = ROOT / "scripts/examples/recipe-cards-de_DE.po"

# Hand-written from the example's source: each translatable
# message as (msgctxt, msgid, msgid_plural). RecipeCard.render,
# LatestRecipesList.render and SettingsIntro.render (markup lane),
# Kitchen.labelRecipe and Kitchen.askForDish (stock Haxe lane), and the
# settings page title, menu title and field labels (the generated adapter).
SERVER_MESSAGES = {
    ("post title", "%1$s (%2$d min)", None),
    (None, "Name of the dish", None),
    (None, "Ready in %1$d minute", "Ready in %1$d minutes"),
    (None, "Serves %1$d person", "Serves %1$d people"),
    (None, "%1$d min", None),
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
# The generated sanitize callbacks report a value of the wrong type.
GENERATED_MESSAGES = {
    (None, "%1$s: the submitted value is not text; the saved value was kept.", None),
    (None, "%1$s: the submitted value is not a checkbox value; the saved value was kept.", None),
}
# WordPress's labels of a post type and of a hierarchical taxonomy (WP_Post_Type::get_default_labels and
# WP_Taxonomy::get_default_labels), with Recipe and Course in place of Post and Category.
LABELS = {
    (None, label, None)
    for label in (
        "Recipes", "Recipe", "Add Recipe", "Edit Recipe", "New Recipe", "View Recipe", "View Recipes", "Search Recipes",
        "No recipes found.", "No recipes found in Trash.", "All Recipes", "Recipe Archives", "Recipe Attributes", "Insert into recipe",
        "Uploaded to this recipe", "Filter recipes list", "Recipes list navigation", "Recipes list", "Recipe published.",
        "Recipe published privately.", "Recipe reverted to draft.", "Recipe trashed.", "Recipe scheduled.", "Recipe updated.", "Recipe Link",
        "Courses", "Course", "Search Courses", "All Courses", "Parent Course", "Parent Course:", "Edit Course", "View Course", "Update Course",
        "Add Course", "New Course Name", "No courses found.", "No courses", "Filter by course", "Courses list navigation", "Courses list",
        "&larr; Go to Courses", "Course Link",
    )
}
# The edit views of the blocks, in the editor script: CardEditor, LatestRecipesEditor and IngredientViews (tr and trn,
# compiled by Genes). The card's cooking time is the public card's "Ready in" message and its label "Recipe" is the
# post type's, so make-pot merges each pair. Then the
# panel of a recipe's fields (Editor.metaPanel): its title, the labels of Recipe's fields but "Vegetarian", which is
# the card's tag, and the generated help text of a number field.
EDITOR_MESSAGES = {
    (None, "Loading the recipes.", None),
    (None, "Loading the recipe.", None),
    (None, "Choose a recipe", None),
    (None, "The card shows the recipe that you choose.", None),
    (None, "There is no such recipe any more. Choose another one.", None),
    (None, "Save in the recipe", None),
    (None, "The recipe was not changed. You need the right to edit it.", None),
    (None, "Ingredient", None),
    (None, "Weight in grams", None),
    (None, "0 when it has no weight, such as salt.", None),
    (None, "Latest recipes: %1$d", None),
    (None, "Show one more", None),
    (None, "Recipe details", None),
    (None, "Cooking time in minutes", None),
    (None, "Servings", None),
    (None, "Enter a whole number from -2147483648 to 2147483647.", None),
    (None, "WordPress could not read the saved value. This field shows its default.", None),
}
# Every message with a translators: comment, with the comment: tr names a value by its last field
# (markup/RecipeCard.hx), or takes the text as its `comment` option (markup/SettingsIntro.hx).
COMMENTS = {
    "Ready in %1$d minute": "translators: %1$d: minutes",
    "Serves %1$d person": "translators: %1$d: servings",
    "%1$d min": "translators: %1$d: minutes",
    "yes": "translators: whether cards show the cooking time",
    **{message[1]: "translators: %1$s: the label of a settings field" for message in GENERATED_MESSAGES},
}


def check_extraction(package: Path, scratch: Path) -> dict[str, object]:
    """WP-CLI's `wp i18n make-pot` on the plugin's folder finds exactly the hand-written messages, in PHP and the editor script."""
    work = scratch / "extraction"
    with zipfile.ZipFile(package) as archive:
        archive.extractall(work)
    entries, warnings_text, pot = wp_i18n.make_pot(work, SLUG)
    found = set(entries)
    expected = SERVER_MESSAGES | LABELS | EDITOR_MESSAGES | GENERATED_MESSAGES
    require(found == expected, f"make-pot found other messages:\n  missing {sorted(expected - found, key=str)}\n  extra {sorted(found - expected, key=str)}")
    # make-pot gives a translators: comment to every call on the comment's line and the next, so a plain tr after a
    # commented one, such as "Vegetarian" after the servings and "no" after "yes", must be on a line of its own.
    commented = {message[1]: comments for message, comments in entries.items() if any(comment.startswith("translators: ") for comment in comments)}
    require(commented == {msgid: [comment] for msgid, comment in COMMENTS.items()}, f"make-pot found other translators: comments: {commented!r}")
    # make-pot warns about a text with placeholders and no translators: comment
    # before it. Stock Haxe cannot write one for the title filter's text in the
    # private runtime (wordpresshx-khj.1.54), and Genes not yet for a text of the
    # editor script (wordpresshx-khj.1.70); every other text has one.
    warnings = [line for line in warnings_text.splitlines() if "translators:" in line]
    require(
        sorted(re.findall(r'The string "(.*?)" contains placeholders', "\n".join(warnings))) == ["%1$s (%2$d min)", "Latest recipes: %1$d"] and len(warnings) == 2,
        f"make-pot translators: warnings differ from the expected ones:\n{warnings_text}",
    )
    return {"messages": len(found), "missingTranslatorsComments": len(warnings), "pot": pot}


def make_german(scratch: Path, pot: Path) -> dict[str, object]:
    """The hand-written German translation, with the built plugin's references, compiled by WP-CLI, not by WordPressHx."""
    work = scratch / "languages"
    work.mkdir()
    (work / pot.name).write_bytes(pot.read_bytes())
    compiled = wp_i18n.translate(work, work / pot.name, GERMAN_PO, SLUG)
    # make-json writes one file for each script, named after the md5 of its path in the plugin, where
    # load_script_textdomain() looks: the generated scripts of the blocks and of the recipe's panel.
    scripts = (b"editor/editor.js", b"editor/extensions.js")
    expected = sorted(work / "compiled" / f"{SLUG}-de_DE-{hashlib.md5(script).hexdigest()}.json" for script in scripts)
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


def check_german(site: Site, scratch: Path, admin: Session, visitor: Session, mo: dict[str, object], recipes: dict[str, object]) -> list[str]:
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
        # The recipe "Syrup, three ways": one minute, one person, vegetarian.
        syrup = recipes["ids"]["published"]["syrup"]
        status, post = admin.rest("POST", "/wp/v2/posts", {"title": "Tofu", "status": "publish", "content": card_content(syrup) + "<!-- wp:recipe-cards/latest-recipes /-->"})
        require(status == 201, f"creating the German card post: {status} {post!r}")
        page = public_page(visitor, post["link"])
        for expected in (
            # _n chooses the singular form for one.
            '<p class="recipe-card__time">Fertig in 1 Minute</p>',
            '<p class="recipe-card__servings">Für 1 Person</p>',
            '<p class="recipe-card__tag">&lt;b&gt;Vegetarisch&lt;/b&gt;</p>',
        ):
            require(expected in page, f"the German card page lacks {expected!r}")
        status, public = visitor.rest("GET", f"/wp/v2/{POST_TYPE}/{syrup}")
        require(status == 200 and public["title"]["rendered"] == "Syrup, three ways (1 Min.)", f"the German title is {public.get('title')!r}")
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
        latest = public_page(visitor, recipes["blocks"]["link"])
        for expected in ('<h2 class="latest-recipes__title">Neueste Rezepte</h2>', '<span class="latest-recipes__time">1 Min.</span>'):
            require(expected in latest, f"the German latest recipes page lacks {expected!r}")
        # The names of the post type and the taxonomy in the admin menu.
        for expected in (">Rezepte</div>", ">Gänge &amp; mehr</a>"):
            require(expected in settings, f"the German admin menu lacks {expected!r}")
        for name, content in (("card page", page), ("settings page", settings)):
            require("<b>" not in content, f"a translation's <b> reached the {name} as markup")
        # The block's edit view in the editor, from the editor script's JSON translation.
        editor = run_playwright(site, scratch, "first-vertical-german-playwright.mjs", "german-editor", [str(post["id"]), "recipe-cards/card"])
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
        "latest-recipes-heading-and-time",
        "admin-menu-post-type-and-taxonomy",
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


def check_namespace_variant(site: Site, scratch: Path, admin: Session, package: Path, mo: dict[str, object], recipe: int) -> str:
    """Recipe Cards with its card block named acme-kitchen/card: its edit view is German, because block.json names the slug.

    WordPress gives the block's editor script the translations of block.json's
    textdomain; with the namespace there instead of the slug, the edit view
    would stay English. Deleting the main plugin removed its language files,
    so they are installed again. It kept the recipes, so this second
    installation has them.
    """
    install_and_activate(site, package)
    answer = admin.rest("GET", f"/recipe-cards/v1/recipes/{recipe}")
    require(answer == (200, facts(recipe, DISH, recipe_link("lemon-pancakes"), 35, 2, True, "Dessert")), f"the recipe did not come back: {answer!r}")
    status, _ = admin.rest("POST", f"/wp/v2/{POST_TYPE}/{recipe}", {"meta": {"_recipe_cards_minutes": 1}})
    require(status == 200, f"setting one minute returned {status}")
    install_german(site, mo)
    _, language = site.php("/opt/wordpresshx/first-vertical-wordpress.php", "language", "de_DE")
    require(language == {"WPLANG": "de_DE"}, f"setting the site language failed: {language!r}")
    try:
        content = card_content(recipe).replace("recipe-cards/card", "acme-kitchen/card") + "<!-- wp:recipe-cards/latest-recipes /-->"
        status, post = admin.rest("POST", "/wp/v2/posts", {"title": "Tofu", "status": "draft", "content": content})
        require(status == 201, f"creating the namespace variant's post: {status} {post!r}")
        evidence = run_playwright(site, scratch, "first-vertical-german-playwright.mjs", "namespace-editor", [str(post["id"]), "acme-kitchen/card"])
        require(evidence.get("editView") == "german-escaped", f"German edit view of acme-kitchen/card: {evidence!r}")
    finally:
        site.php("/opt/wordpresshx/first-vertical-wordpress.php", "language", "default")
        site.php("/opt/wordpresshx/plugin-zip-wordpress.php", "remove", PLUGIN, user="www-data")
    return "recipe-back-and-acme-kitchen-card-edit-view-german"


def call_client(site: Site, project: Path, slug: str, users: dict[str, Session]) -> str:
    """Call the routes of `slug` with the client package that wphx wrote into the project."""
    headers = {
        who: {"Cookie": "; ".join(f"{name}={value}" for name, value in session.cookies.items()), "X-WP-Nonce": session.rest_nonce}
        for who, session in users.items()
    }
    result = subprocess.run(
        ["node", str(ROOT / "scripts/examples/first-vertical-client.mjs"), slug, str(project / "dist" / f"{slug}-client"), f"http://127.0.0.1:{site.port()}/?rest_route=/"],
        env={**os.environ, "WORDPRESSHX_TEST_HEADERS": json.dumps(headers)},
        stderr=sys.stderr,
        check=False,
    )
    require(result.returncode == 0, f"the REST client of {slug} failed in WordPress")
    return "passed"


def check_cases(users: dict[str, Session]) -> None:
    """Send each case of workshop-desk-rest-cases.json as a plain request; first-vertical-client.mjs sends it with the client."""
    for case in json.loads((ROOT / "scripts/examples/workshop-desk-rest-cases.json").read_text(encoding="utf-8")):
        method, _, path = case["route"].partition(" ")
        values = dict(case["values"])
        route = f"/{rest_client.SLUG}/v1" + re.sub(r"\{(\w+)\}", lambda name: str(values.pop(name[1])), path)
        sent = {"query": urllib.parse.urlencode(values)} if method == "GET" else {"body": values}
        status, answer = users[case["as"]].rest(method, route, **sent)
        found = answer if status == 200 else answer.get("code")
        require((status, found) == (case["status"], case.get("answer", case.get("code"))), f"{case['case']}: {case['as']} {method} {route}: {status} {answer!r}")


def check_write_client(site: Site, project: Path, visitor: Session, admin: Session) -> str:
    """Install the plugin of test-rest-client.py and call its routes with its client."""
    slug = rest_client.SLUG
    site.copy(project / "dist" / f"{slug}.zip", f"/opt/wordpresshx/{slug}.zip")
    _, installed = site.php("/opt/wordpresshx/plugin-zip-wordpress.php", "install", f"/opt/wordpresshx/{slug}.zip", "ziparchive", user="www-data", prints_html=True)
    require(installed["result"] is True, f"{slug} did not install: {installed!r}")
    _, activation = site.php("/opt/wordpresshx/activate-plugin.php", f"{slug}/{slug}.php", "Workshop\\Desk\\Bootstrap")
    require(activation.get("active") is True and activation.get("error") is None, f"{slug} did not activate: {activation!r}")
    subscriber = Session(site.port(), site.php_version)
    subscriber.log_in(SUBSCRIBER)
    check_cases({"visitor": visitor, "admin": admin, "subscriber": subscriber})
    return call_client(site, project, slug, {"admin": admin, "subscriber": subscriber})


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


def sdk_names() -> list[tuple[str, str]]:
    """Each name that the SDK's Haxe imports from a package of WordPress, such as ("block-editor", "InnerBlocks")."""
    names = {
        match
        for folder in ("packages/gutenberg/src", "packages/cli/project-api")
        for path in (ROOT / folder).rglob("*.hx")
        for match in re.findall(r"""@:jsRequire\(["']@wordpress/([a-z0-9-]+)["'], ["'](\w+)["']""", path.read_text(encoding="utf-8"))
    }
    require(len(names) >= 30, f"the search found only {sorted(names)}")
    return sorted(names)


def run_editor(site: Site, scratch: Path) -> dict[str, object]:
    # SCRIPT_DEBUG makes WordPress load React's development build, which
    # reports React's warnings; the script fails on any of them.
    _, on = site.php("/opt/wordpresshx/first-vertical-wordpress.php", "script-debug", "on")
    require(on == {"scriptDebug": True}, f"unexpected SCRIPT_DEBUG change: {on!r}")
    try:
        arguments = [json.dumps(sdk_names()), *(["current-wordpress"] if site.current else [])]
        return run_playwright(site, scratch, "first-vertical-playwright.mjs", "playwright", arguments)
    finally:
        site.php("/opt/wordpresshx/first-vertical-wordpress.php", "script-debug", "off")


# An option of a plugin whose slug extends recipe-cards: it has the plugin's
# option prefix, recipe_cards_, but the plugin does not own it.
DECOY_OPTION = ("recipe_cards_pro_license", "pro-license-key")


def replace_plugin(site: Site, admin: Session, package: Path, comparison: str, notice: str, outcome: str, slug: str = SLUG) -> None:
    """Upload a ZIP of the installed plugin as its owner does: Upload Plugin, then "Replace current with uploaded".

    The expected texts are of WordPress 7.0's Plugin_Installer_Skin::do_overwrite and Plugin_Upgrader::install_strings.
    """
    status, _, page = admin.request("GET", "/wp-admin/plugin-install.php?tab=upload")
    form = re.search(r'<form[^>]* class="wp-upload-form".*?</form>', page, re.S)
    require(status == 200 and form is not None, f"no upload form: {status}")
    status, _, page = admin.request(
        "POST",
        "/wp-admin/update.php?action=upload-plugin",
        [("_wpnonce", nonce(form[0])), ("install-plugin-submit", "Install Now")],
        upload=("pluginzip", package),
    )
    replace = re.search(r'<a class="button button-primary update-from-upload-overwrite" href="([^"]+)"', page)
    require(
        status == 200 and "This plugin is already installed." in page and comparison in page and notice in page and replace is not None,
        f"WordPress does not offer to replace the plugin: {status} {page[-6000:]}",
    )
    status, _, page = admin.request("GET", "/wp-admin/" + html.unescape(replace[1]))
    require(status == 200 and f"<p>{outcome}</p>" in page, f"WordPress did not replace the plugin: {status} {page[-6000:]}")
    # The folder holds exactly the uploaded ZIP's files: none of the other version is left.
    listed = site.run("exec", "--no-TTY", SERVICE, "sh", "-c", f"cd /var/www/html/wp-content/plugins/{slug} && find . -type f -exec sha256sum {{}} +")
    installed = {path.removeprefix("./"): digest for digest, path in (line.split("  ", 1) for line in listed.splitlines())}
    require(installed == package_files(package, slug), f"the plugin's folder differs from the ZIP: {sorted(installed)}")


def check_update(site: Site, visitor: Session, admin: Session, package: Path, following: Path, recipe: int, other: int) -> str:
    """The next version over the active plugin, and the old one back: the site's data stays, and each version does its own work."""
    site.run("exec", "--no-TTY", SERVICE, "mkdir", "-p", "/var/www/html/wp-content/mu-plugins")
    site.copy(OFFLINE, "/var/www/html/wp-content/mu-plugins/wordpresshx-offline.php")
    ingredient = "blocks/ingredient/block.json"
    require(ingredient in package_files(package) and ingredient not in package_files(following), "the next version still has the ingredient block")
    status, _, content = admin.request("GET", SETTINGS_PAGE)
    require(status == 200, f"the settings page returned {status}")
    save_settings(admin, nonce(content), [("recipe_cards_footer", "From our kitchen")])
    status, post = admin.rest("POST", "/wp/v2/posts", {"title": "Card through an update", "status": "publish", "content": card_content(recipe)})
    require(status == 201, f"creating the card post: {status} {post!r}")

    def stored() -> list[object]:
        helper = "/opt/wordpresshx/first-vertical-wordpress.php"
        return [site.php(helper, "options", "active_plugins", *OPTIONS)[1], site.php(helper, "stored", str(recipe))[1]]

    def fields(post_id: int) -> dict[str, object]:
        status, answer = admin.rest("GET", f"/wp/v2/{POST_TYPE}/{post_id}")
        require(status == 200, f"recipe {post_id} returned {status} {answer!r}")
        return answer["meta"]

    def require_working(when: str) -> None:
        """The plugin is active with the site's data, and the card, a route and the settings page show it."""
        require(stored() == before, f"{when}, the site stores {stored()!r}, not {before!r}")
        require(card("From our kitchen", False) in public_page(visitor, post["link"]), f"{when}, the card differs")
        answer = visitor.rest("GET", f"/recipe-cards/v1/recipes/{recipe}")
        require(answer == (200, facts(recipe, DISH, recipe_link("lemon-pancakes"), 35, 2, True, "Dessert")), f"{when}, the route answers {answer!r}")

    before = stored()
    require(before[0]["recipe_cards_footer"] == "From our kitchen" and PLUGIN in before[0]["active_plugins"], f"unexpected options: {before!r}")
    require_working("before the update")
    old_fields = fields(other)
    require("_recipe_cards_calories" not in old_fields, f"version 0.0.0 has calories: {old_fields!r}")

    replace_plugin(
        site,
        admin,
        following,
        '<td class="name-label">Version</td><td>0.0.0</td><td>0.1.0</td>',
        "You are updating a plugin.",
        "Plugin updated successfully.",
    )
    require_working("after the update")
    # The new field and the new setting have their defaults, and take a value.
    require(fields(other) == {**old_fields, "_recipe_cards_calories": 0}, f"the recipe's fields after the update: {fields(other)!r}")
    status, _ = admin.rest("POST", f"/wp/v2/{POST_TYPE}/{other}", {"meta": {"_recipe_cards_calories": 320}})
    require(status == 200 and fields(other) == {**old_fields, "_recipe_cards_calories": 320}, f"setting the calories returned {status}")
    status, _, content = admin.request("GET", SETTINGS_PAGE)
    greeting = re.search(r'<input[^>]*name="recipe_cards_greeting"[^>]*>', content)
    require(status == 200 and greeting is not None and 'value="Enjoy your meal"' in greeting[0], f"the new setting: {greeting}")

    replace_plugin(
        site,
        admin,
        package,
        '<td class="name-label">Version</td><td>0.1.0</td><td class="warning">0.0.0</td>',
        "You are uploading an older version of a current plugin.",
        "Plugin downgraded successfully.",
    )
    require_working("after the old version came back")
    require(fields(other) == old_fields, f"the recipe's fields in the old version: {fields(other)!r}")
    status, _, content = admin.request("GET", SETTINGS_PAGE)
    require(status == 200 and "recipe_cards_greeting" not in content, "the old version shows the new setting")
    # What only the new version knows stays in the database, for the next update.
    _, kept = site.php("/opt/wordpresshx/first-vertical-wordpress.php", "stored", str(other))
    require(kept["meta"].get("_recipe_cards_calories") == ["320"], f"the calories are stored as {kept!r}")
    save_settings(admin, nonce(content), [("recipe_cards_footer", DEFAULT_FOOTER), ("recipe_cards_show_time", "1")])
    return "updated-and-back-with-settings-recipes-and-card-kept"


def remove_and_check(site: Site, visitor: Session, admin: Session, recipe: int, card_link: str) -> str:
    def kept() -> object:
        return site.php("/opt/wordpresshx/first-vertical-wordpress.php", "stored", str(recipe))[1]

    # The recipe of check_titles, as the database has it.
    stored = {
        "post": f"{POST_TYPE}/publish/{DISH}",
        "meta": {"_recipe_cards_minutes": ["35"], "_recipe_cards_servings": ["2"], "_recipe_cards_vegetarian": ["1"]},
        "courses": [f"{TAXONOMY}/dessert/Dessert"],
    }
    require(kept() == stored, f"the recipe is stored as {kept()!r}")
    # The text of an ingredient is in the post itself, so it is on the page with and without the plugin.
    status, dough = admin.rest("POST", "/wp/v2/posts", {"title": "Dough", "status": "publish", "content": INGREDIENT})
    require(status == 201 and dough["content"]["raw"] == INGREDIENT, f"creating the post with an ingredient: {status} {dough!r}")
    ingredient = '<p class="wp-block-recipe-cards-ingredient">250 g flour (9 oz)</p>'
    require(ingredient in public_page(visitor, dough["link"]), "the ingredient is not on its page")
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
    # The recipes are the site owner's own: they stay, with their fields and courses.
    require(kept() == stored, f"deleting the plugin changed the recipe: {kept()!r}")
    # With the plugin gone, its route and its post type no longer exist, and the block comment renders nothing
    # (WordPress renders an unregistered self-closing block as its empty inner HTML).
    for route in ("/recipe-cards/v1/convert/250", f"/wp/v2/{POST_TYPE}/{recipe}"):
        status, body = visitor.rest("GET", route)
        require((status, body) == (404, NO_ROUTE), f"{route} survived removal: {status} {body!r}")
    page = public_page(visitor, card_link)
    require('class="recipe-card__dish"' not in page, "the block still renders after removal")
    require(ingredient in public_page(visitor, dough["link"]), "the ingredient went with the plugin")
    return "deactivated-deleted-options-routes-block-gone-recipes-and-ingredient-kept"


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


def hostile_failures(site: Site, visitor: Session, admin: Session, package: Path, hostile: int) -> dict[str, str]:
    """Send hostile requests to the installed plugin; return what each one got, for those that got through.

    It leaves the settings at their defaults.
    """
    failures: dict[str, str] = {}

    direct = direct_php_requests(visitor, package)
    if direct:
        failures["direct-php-files"] = " ".join(direct)

    # The block editor's preview route renders a block with the attributes of the request, for any user who
    # may edit posts, such as an author.
    author = Session(visitor.port, visitor.php_version)
    author.log_in(AUTHOR)
    preview = "/wp/v2/block-renderer/recipe-cards/card"
    # The recipe whose name is markup: a script and an image with an event handler.
    answer = author.rest("POST", preview, {"context": "edit", "attributes": {"recipe": hostile}})
    rendered = (
        f'<article class="recipe-card wp-block-recipe-cards-card"><h2 class="recipe-card__dish"><a href="{recipe_link("alertlatest")}">{ESCAPED_HOSTILE_NAME}</a></h2>'
        '<p class="recipe-card__time">Ready in 30 minutes</p><p class="recipe-card__servings">Serves 4 people</p>'
        f'<p class="recipe-card__footer">{DEFAULT_FOOTER}</p></article>'
    )
    if answer != (200, {"rendered": rendered}):
        failures["recipe-name-markup"] = repr(answer)
    # The attribute types of block.json, which WordPress checks: an object for the Int.
    status, body = author.rest("POST", preview, {"context": "edit", "attributes": {"recipe": {"more": 1}}})
    if (status, body.get("code")) != (400, "rest_invalid_param"):
        failures["block-attribute-type"] = f"{status} {body!r}"

    # A write without a user, to the route that corrects a recipe.
    status, body = visitor.rest("PATCH", f"/recipe-cards/v1/recipes/{hostile}", {"minutes": 5})
    if (status, body.get("code")) != (401, "rest_forbidden"):
        failures["write-without-permission"] = f"{status} {body!r}"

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


HOSTILE_CHECKS = ["block-attribute-type", "direct-php-files", "oversize-setting", "recipe-name-markup", "undeclared-setting", "write-without-permission"]


def check_hostile_requests(site: Site, visitor: Session, admin: Session, package: Path, hostile: int) -> list[str]:
    failures = hostile_failures(site, visitor, admin, package, hostile)
    require(failures == {}, f"hostile requests got through: {failures!r}")
    return HOSTILE_CHECKS


# (the end of the file's name in the ZIP, what the generated file has, what the weakened copy has there). Each
# text must be in the file, so a changed generator cannot turn a weakening into nothing.
WEAKENINGS = (
    # The files' URLs run them without WordPress.
    ("/includes/register-adapters.php", "if ( ! defined( 'ABSPATH' ) ) {\n\treturn;\n}\n", ""),
    ("/includes/autoload.php", "if ( ! defined( 'ABSPATH' ) ) {\n\treturn false;\n}\n", ""),
    ("/includes/runtime.php", "if ( ! defined( 'ABSPATH' ) ) {\n\treturn false;\n}\n", ""),
    ("/recipe/cards/Kitchen.php", "if (!defined('ABSPATH')) { return; }\n", ""),
    # The card prints the name as it is, and block.json admits an object for the recipe's ID.
    ("/10_RecipeCard.php", "\\esc_html( $recipe['dish'] )", "$recipe['dish']"),
    ("/blocks/card/block.json", '"type":"integer"', '"type":["integer","object"]'),
    # The route that corrects a recipe lets everybody in. Posts.update still asks for the right to edit the recipe.
    ("/includes/PrivateBridge.php", "\t\treturn \\current_user_can( 'edit_posts' );\n", "\t\treturn true;\n"),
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
        (health["phpVersion"], health["wordpressVersion"]) == (site.php_version, site.wordpress_version),
        f"the site is not WordPress {site.wordpress_version} on PHP {site.php_version}: {health!r}",
    )
    for helper in ("scripts/scaffold/plugin-zip-wordpress.php", "compiler/wordpress/runtime/activate-plugin.php", "scripts/examples/first-vertical-wordpress.php"):
        site.copy(ROOT / helper, "/opt/wordpresshx/" + Path(helper).name)
    _, prepared = site.php("/opt/wordpresshx/first-vertical-wordpress.php", "prepare", *SUBSCRIBER)
    require(
        prepared == {"home": f"http://{HOST}", "subscriber": {"roles": ["subscriber"], "editPosts": False, "manageOptions": False}},
        f"unexpected site preparation: {prepared!r}",
    )


def use_over_http(site: Site, package: Path) -> tuple[Session, Session, dict[str, object]]:
    """Steps 1 and 2: install and activate the ZIP, then use the plugin over HTTP; return the visitor, the administrator and the results."""
    installed = install_and_activate(site, package)
    port = site.port()
    visitor, admin, subscriber = (Session(port, site.php_version) for _ in range(3))
    admin.log_in(ADMIN)
    subscriber.log_in(SUBSCRIBER)
    sessions = {None: visitor, "admin": admin, "subscriber": subscriber}
    used = {"install": installed, "routes": check_routes(sessions), "recipes": check_recipes(site, sessions)}
    ids = used["recipes"]["ids"]
    used["titles"] = check_titles(admin, visitor, ids["dessert"])
    used["settings"] = check_settings(site, admin, subscriber, visitor, used["titles"]["recipe"])
    used["hostileRequests"] = check_hostile_requests(site, visitor, admin, package, ids["published"]["hostile"])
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
        visitor, admin, used = use_over_http(site, package)
        requires_php = used["install"]["requiresPhp"]
        require(
            site.php_version.startswith(f"{requires_php}."),
            f"the plugin's header says Requires PHP: {requires_php}, but this site runs {site.php_version}",
        )
        # The page whose card must be gone after removal; on PHP 8.4 the editor check publishes it.
        status, post = admin.rest("POST", "/wp/v2/posts", {"title": "Card", "status": "publish", "content": card_content(used["titles"]["recipe"])})
        require(status == 201 and card(DEFAULT_FOOTER, True) in public_page(visitor, post["link"]), f"the card is not on its page: {status} {post!r}")
        removal = remove_and_check(site, visitor, admin, used["titles"]["recipe"], post["link"])
        require_no_php_errors(site, "while the plugin was installed, used and removed")
        controls = check_floor_controls(site, visitor, admin, package, scratch, used["recipes"]["ids"]["published"]["hostile"])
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


def check_floor_controls(site: Site, visitor: Session, admin: Session, package: Path, scratch: Path, hostile: int) -> list[str]:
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
        return failure_of(lambda: install_and_activate(site, changed))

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
    install_and_activate(site, weakened)
    failures = hostile_failures(site, visitor, admin, weakened, hostile)
    require(sorted(failures) == HOSTILE_CHECKS, f"the weakened copy passed {sorted(set(HOSTILE_CHECKS) - set(failures))}: {failures!r}")
    # The loader fails with the runtime file it requires.
    direct = failures["direct-php-files"].split(" ")
    require(
        len(direct) == 4 and {name.rsplit("/", 1)[1] for name in direct} == {"Kitchen.php", "autoload.php", "register-adapters.php", "runtime.php"},
        f"other files of the weakened copy failed: {direct!r}",
    )
    require('<script>alert("latest")</script>' in failures["recipe-name-markup"], f"the weakened card holds no script: {failures!r}")
    remove()
    return ["php8-syntax", "notice", "stray-output", "without-protections"]


PLUGIN_CHECK_VERSION = "2.2.0"
PLUGIN_CHECK_SHA256 = "c9d26a644c4be2f7eb6223e837b2b38a9780a7873e7db30f49507412d541243b"


def install_plugin_check(site: Site, scratch: Path) -> None:
    """Run the pinned WP-CLI phar inside the same WordPress container that installed Recipe Cards."""
    archive = scratch / "plugin-check.zip"
    url = f"https://downloads.wordpress.org/plugin/plugin-check.{PLUGIN_CHECK_VERSION}.zip"
    subprocess.run(["bash", str(ROOT / "scripts/ci/fetch.sh"), "curl", "--fail", "--silent", "--show-error", "--location", url, "-o", str(archive)], check=True)
    require(hashlib.sha256(archive.read_bytes()).hexdigest() == PLUGIN_CHECK_SHA256, "Plugin Check ZIP differs from the pinned release")
    with zipfile.ZipFile(archive) as package:
        require(all(name.startswith("plugin-check/") and ".." not in Path(name).parts for name in package.namelist()), "unexpected Plugin Check archive path")
        package.extractall(scratch)
    site.copy(scratch / "plugin-check", "/var/www/html/wp-content/plugins/plugin-check")
    phar = scratch / "wp-cli.phar"
    with phar.open("wb") as output:
        subprocess.run(["docker", "run", "--rm", "--network", "none", "--entrypoint", "cat", wp_i18n.WP_CLI_IMAGE, "/usr/local/bin/wp"], check=True, stdout=output)
    site.copy(phar, "/opt/wordpresshx/wp-cli.phar")
    site.run("exec", "--no-TTY", "--user", "www-data", SERVICE, "php", "/opt/wordpresshx/wp-cli.phar", "plugin", "activate", "plugin-check")


def plugin_errors(site: Site) -> list[str]:
    """Plugin Check 2.2.0 exits zero even on findings. A clean result has a success line instead of JSON."""
    # Plugin Check switches to its temporary tables before wp_cookie_constants()
    # reads home. Give this root install its normal cookie path so a cold cache
    # never queries wp_pc_options before it exists and prints HTML ahead of JSON.
    output = site.run(
        "exec", "--no-TTY", "--user", "www-data", SERVICE, "php", "/opt/wordpresshx/wp-cli.phar", "plugin", "check", SLUG,
        "--exec=define('COOKIEPATH', '/');",
        "--require=/var/www/html/wp-content/plugins/plugin-check/cli.php", "--ignore-warnings", "--format=strict-json", "--no-color",
    ).strip()
    if output == "Success: Checks complete. No errors found.":
        return []
    findings = json.loads(output)
    require(isinstance(findings, list) and findings and all(row["type"] == "ERROR" for row in findings), f"unexpected Plugin Check output: {output}")
    return sorted(row["code"] for row in findings)


def check_directory_plugin(site: Site, scratch: Path, cli: Path, private: Path) -> dict[str, object]:
    """Compare two installed ZIPs on the current WordPress release. Never publish either plugin."""
    tested = ".".join(site.wordpress_version.split(".")[:2])
    package = first_vertical_build.build_directory_plugin(cli, scratch / "directory", tested)
    install_plugin_check(site, scratch)
    install_and_activate(site, private)
    control = plugin_errors(site)
    require(control == ["no_plugin_readme", "plugin_updater_detected"], f"unexpected private plugin findings: {control!r}")
    site.php("/opt/wordpresshx/plugin-zip-wordpress.php", "remove", PLUGIN, user="www-data")
    install_and_activate(site, package)
    errors = plugin_errors(site)
    require(not errors, f"Plugin Check errors in the directory ZIP: {errors!r}")
    return {"version": PLUGIN_CHECK_VERSION, "privateErrors": control, "directoryErrors": errors}


def run(cli: Path, current: bool = False) -> dict[str, object]:
    started = time.monotonic()
    seconds: dict[str, int] = {}

    def lap(phase: str) -> None:
        seconds[phase] = round(time.monotonic() - started) - sum(seconds.values())

    with tempfile.TemporaryDirectory(prefix="wordpresshx-first-vertical-wp-") as raw:
        scratch = Path(raw)
        built = build_projects(cli, scratch)
        # The ZIP that the site below installs holds no secret.
        subprocess.run([sys.executable, str(ROOT / "scripts/security/scan-built-zips.py"), str(built["package"])], check=True)
        lap("build")
        extraction = check_extraction(built["package"], scratch)
        mo = make_german(scratch, extraction.pop("pot"))
        lap("extraction")
        site = Site(current=current)
        try:
            prepare_site(site)
            lap("wordpressStart")
            visitor, admin, used = use_over_http(site, built["package"])
            clients = {SLUG: call_client(site, built["project"], SLUG, {"admin": admin})}
            lap("installAndHttp")
            editor = run_editor(site, scratch)
            run_playwright(site, scratch, "first-vertical-accessibility-playwright.mjs", "accessibility", [])
            lap("editor")
            german = check_german(site, scratch, admin, visitor, mo, used["recipes"])
            lap("german")
            update = check_update(site, visitor, admin, built["package"], built["nextVersion"], used["titles"]["recipe"], used["recipes"]["ids"]["published"]["hostile"])
            lap("update")
            removal = remove_and_check(site, visitor, admin, used["titles"]["recipe"], editor["link"])
            lap("removal")
            namespace = check_namespace_variant(site, scratch, admin, built["namespaceVariant"], mo, used["titles"]["recipe"])
            lap("namespace")
            clients[rest_client.SLUG] = check_write_client(site, built["clientProject"], visitor, admin)
            lap("writeClient")
            directory = {}
            if current:
                directory = {"pluginCheck": check_directory_plugin(site, scratch, cli, built["package"])}
                lap("pluginCheck")
        finally:
            site.down()
        php_floor = {}
        if not current:
            php_floor = {"phpFloor": check_php_floor(built["package"], scratch)}
            lap("phpFloor")
    return {
        "check": "wordpresshx-first-vertical-wordpress-v1",
        "build": built["summary"],
        "install": used["install"],
        "routes": used["routes"],
        "recipes": used["recipes"],
        "titleFilter": "labelled-in-rest-and-page",
        "settings": used["settings"],
        "hostileRequests": used["hostileRequests"],
        "editor": {name: editor[name] for name in ("recipe", "firstContent", "secondContent", "latestContent")},
        "extraction": extraction,
        "german": german,
        "update": update,
        "removal": removal,
        "namespaceVariant": namespace,
        "restClients": clients,
        **php_floor,
        **directory,
        "wordpress": site.wordpress_version,
        "seconds": {**seconds, "total": round(time.monotonic() - started)},
        "outcome": "passed",
    }


def build_projects(cli: Path, scratch: Path) -> dict[str, object]:
    """Build and check the four projects at the same time: each has its own folder."""
    with ThreadPoolExecutor() as pool:
        recipe_cards = pool.submit(first_vertical_build.build, cli, scratch / "build")
        variant = pool.submit(first_vertical_build.build_namespace_variant, cli, scratch / "variant")
        following = pool.submit(first_vertical_build.build_next_version, cli, scratch / "next")
        client = pool.submit(rest_client.build, cli, scratch / "client")
        return {**recipe_cards.result(), "namespaceVariant": variant.result(), "nextVersion": following.result(), "clientProject": client.result()}


def main() -> None:
    if len(sys.argv) == 2:
        cli = Path(sys.argv[1])
        result = run(cli)
    elif len(sys.argv) == 3 and sys.argv[1] == "--current-wordpress":
        cli = Path(sys.argv[2])
        result = run(cli, current=True)
    elif len(sys.argv) == 3 and sys.argv[1] == "--php-floor":
        with tempfile.TemporaryDirectory(prefix="wordpresshx-first-vertical-floor-") as raw:
            result = check_php_floor(Path(sys.argv[2]).resolve(), Path(raw))
    else:
        raise SystemExit("usage: test-first-vertical.py [--current-wordpress] <packages/cli/build/wphx.js> | --php-floor <recipe-cards.zip>")
    print(json.dumps(result, sort_keys=True, separators=(",", ":")))


if __name__ == "__main__":
    main()
