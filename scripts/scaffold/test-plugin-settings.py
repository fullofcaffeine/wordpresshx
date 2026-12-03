#!/usr/bin/env python3
"""A Haxe-only settings page, built by wphx and used in real WordPress 7.0.

The plugin source is two Haxe files: a WordPress.plugin declaration with one
SettingsPage.options page (a text setting and a checkbox) and the typed
sanitize methods. The compiled wphx CLI given as the first argument builds it;
this script checks the generated registrations, installs the plugin on a
fresh checksum-pinned WordPress 7.0/MySQL site, and then drives the page over
HTTP as an administrator and as a subscriber.

Every expected value below is written by hand from WordPress 7.0 behavior:
add_options_page refuses the page to a user without the capability with
"Sorry, you are not allowed to access this page." (wp-admin/includes/menu.php);
options.php refuses a user without manage_options with "You need a higher
level of permission." and a bad nonce with "The link you followed has
expired." (check_admin_referer, wp_nonce_ays), trims and unslashes each
submitted value, passes it through sanitize_option, stores it with
update_option (a false value is stored as an empty string, true as "1"), and
redirects with settings-updated=true; esc_attr writes & < > " ' as
&amp; &lt; &gt; &quot; &#039;.
"""

from __future__ import annotations

import http.client
import json
import re
import subprocess
import sys
import tempfile
import urllib.parse
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
COMPOSE_FILE = ROOT / "docker/wordpress/compose.yml"
SLUG = "greeting-settings"
PAGE = f"/wp-admin/options-general.php?page={SLUG}"
ADMIN = ("wordpresshx_admin", "wordpresshx-test-only")
SUBSCRIBER = ("wordpresshx_subscriber", "wordpresshx-subscriber-test-only")
HOSTILE = '"><script>alert(1)</script>'

SITE_SOURCE = """package greeting.settings;

import wordpresshx.WordPress;

/** Haxe-owned plugin authority; identity and native PHP are derived. */
final class Site {
\tpublic static final definition = WordPress.plugin({
\t\tsettingsPages: [
\t\t\tSettingsPage.options({
\t\t\t\tslug: "greeting-settings",
\t\t\t\ttitle: "Greeting settings",
\t\t\t\tmenuTitle: "Greeting",
\t\t\t\tcapability: SettingsCapability.ManageOptions,
\t\t\t\tsettings: [
\t\t\t\t\tSetting.field("greeting_settings_text", "Greeting text", Greeting.cleanText),
\t\t\t\t\tSetting.field("greeting_settings_shout", "Shout the greeting", Greeting.keepShout)
\t\t\t\t]
\t\t\t})
\t\t]
\t});
}
"""

GREETING_SOURCE = """package greeting.settings;

/** Typed sanitizers for the greeting settings. */
final class Greeting {
\t/** Keeps at most the first 40 characters of the submitted text. */
\tpublic static function cleanText(value:String):String {
\t\treturn value.length > 40 ? value.substr(0, 40) : value;
\t}

\tpublic static function keepShout(value:Bool):Bool {
\t\treturn value;
\t}
}
"""

# Hand-written native registrations, each with no arguments: the page on
# admin_menu, the settings on init (as core registers its own), and the
# section and fields on admin_init.
EXPECTED_REGISTRATIONS = (
    "<?php\n\n"
    "declare(strict_types=1);\n\n"
    "\\add_action( 'admin_menu', array( \\Greeting\\Settings\\PrivateBridge::class, 'register_settings_pages' ), 10, 0 );\n"
    "\\add_action( 'init', array( \\Greeting\\Settings\\PrivateBridge::class, 'register_settings' ), 10, 0 );\n"
    "\\add_action( 'admin_init', array( \\Greeting\\Settings\\PrivateBridge::class, 'register_settings_fields' ), 10, 0 );\n"
)

EXPECTED_ADAPTER_METHODS = [
    "register_settings_pages():void",
    "register_settings():void",
    "register_settings_fields():void",
    "render_greeting_settings():void",
    "field_greeting_settings_text():void",
    "sanitize_greeting_settings_text(string):string",
    "field_greeting_settings_shout():void",
    "sanitize_greeting_settings_shout(bool):bool",
]

TAMPER_MACRO = """package greeting.settings;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr.Field;
import sys.io.File;
#end

/** Test-only project macro that rewrites the SDK plugin plan after the SDK wrote it. */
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

# (text in the SDK-written plan, replacement, expected WPHX3301 message). A
# project macro can rewrite the plan after Haxe typing succeeded; the plan
# reader must refuse each rewrite before any PHP is emitted.
PLAN_TAMPERING = (
    ('"capability":"manage_options"', '"capability":"read"', "plugin settings page capability is not a reviewed WordPress capability"),
    (
        '"slug":"greeting-settings","title"',
        '"slug":"general","title"',
        "plugin settings page slug must be the plugin slug or start with it",
    ),
    (
        '"name":"greeting_settings_text"',
        '"name":"blogname"',
        "plugin setting name must be a lowercase option name that starts with the plugin slug",
    ),
    (
        '"menuTitle":"Greeting"',
        '"menuTitle":"Greeting & more"',
        "plugin settings menu title is outside the plain-text alphabet WordPress prints as HTML",
    ),
    ('"name":"greeting_settings_shout"', '"name":"greeting_settings_text"', "plugin setting name is duplicated"),
    (
        '"name":"greeting_settings_text"',
        '"name":"greeting_settings_' + "x" * 175 + '"',
        "plugin setting name must be a lowercase option name that starts with the plugin slug",
    ),
    (
        '"label":"Greeting text"',
        '"label":"<b>Greeting</b>"',
        "plugin settings setting label is outside the plain-text alphabet WordPress prints as HTML",
    ),
    ('"type":"Bool"}', '"type":"Int"}', "plugin setting type must be String or Bool"),
    (
        '"methodName":"cleanText","parameters":[{"name":"value","type":"String"}],"returnType":"String"',
        '"methodName":"cleanText","parameters":[{"name":"value","type":"String"}],"returnType":"Bool"',
        "plugin setting sanitize callback greeting.settings.Greeting.cleanText must accept and return the setting type",
    ),
)

SAVED_NOTICE = "<p><strong>Settings saved.</strong></p>"
TEXT_ERROR = "<p><strong>Greeting text: the submitted value is not text; the saved value was kept.</strong></p>"


def text_field(value: str) -> str:
    """The text field row, with the value already escaped."""
    return (
        '<tr><th scope="row"><label for="greeting_settings_text">Greeting text</label></th><td>'
        f'<input type="text" id="greeting_settings_text" name="greeting_settings_text" value="{value}" class="regular-text">'
        "</td></tr>"
    )


def checkbox_field(checked: bool) -> str:
    return (
        '<tr><th scope="row"><label for="greeting_settings_shout">Shout the greeting</label></th><td>'
        '<input type="checkbox" id="greeting_settings_shout" name="greeting_settings_shout" value="1"'
        + (" checked" if checked else "")
        + "></td></tr>"
    )


def run(arguments: list[str], **options) -> subprocess.CompletedProcess[str]:
    return subprocess.run(arguments, text=True, capture_output=True, check=True, **options)


def build_plugin(runtime_root: Path, parent: Path) -> Path:
    cli = ["node", str(runtime_root.resolve() / "index.js")]
    run([*cli, "new", "plugin", SLUG, "--project", str(parent), "--json"])
    project = parent / SLUG
    source_root = project / "src/greeting/settings"
    (source_root / "Site.hx").write_text(SITE_SOURCE, encoding="utf-8")
    (source_root / "Greeting.hx").write_text(GREETING_SOURCE, encoding="utf-8")
    result = subprocess.run([*cli, "build", "--project", str(project), "--json"], text=True, capture_output=True, check=False)
    if result.returncode != 0:
        raise SystemExit(f"wphx build failed ({result.returncode}):\n{result.stdout}\n{result.stderr}")
    events = [json.loads(line) for line in result.stdout.splitlines()]
    quality = next(event for event in events if event.get("stage") == "format-and-static-check" and event.get("event") == "stage-completed")
    if quality["status"] != "passed":
        raise SystemExit(f"generated PHP quality gate did not pass: {quality!r}")
    plugin = project / "build/wordpress" / SLUG
    registrations = (plugin / "includes/register-adapters.php").read_text(encoding="utf-8")
    if registrations != EXPECTED_REGISTRATIONS:
        raise SystemExit(f"unexpected native registrations:\n{registrations}")
    manifest = json.loads((plugin / "private/wordpresshx/runtime-manifest.v2.json").read_text(encoding="utf-8"))
    if manifest["publicBoundary"]["adapterMethods"] != EXPECTED_ADAPTER_METHODS:
        raise SystemExit(f"unexpected adapter methods: {manifest['publicBoundary']!r}")
    reject_tampered_plans(cli, project)
    return plugin


def tree(root: Path) -> dict[str, bytes]:
    return {str(path.relative_to(root)): path.read_bytes() for path in sorted(root.rglob("*")) if path.is_file()}


def reject_tampered_plans(cli: list[str], project: Path) -> None:
    source_path = project / "src/greeting/settings/Site.hx"
    tamper_path = project / "src/greeting/settings/Tamper.hx"
    published = tree(project / "build")
    tamper_path.write_text(TAMPER_MACRO, encoding="utf-8")
    try:
        for original, replacement, message in PLAN_TAMPERING:
            tampered = SITE_SOURCE.replace(
                "final class Site {",
                f"@:build(greeting.settings.Tamper.install('{original}', '{replacement}'))\nfinal class Site {{",
            )
            source_path.write_text(tampered, encoding="utf-8")
            result = subprocess.run([*cli, "build", "--project", str(project), "--json"], text=True, capture_output=True, check=False)
            diagnostics = [
                event["payload"]["diagnostic"]
                for event in map(json.loads, result.stdout.splitlines())
                if event.get("event") == "diagnostic"
            ]
            if result.returncode != 6 or [(item["code"], item["message"]) for item in diagnostics] != [("WPHX3301", message)]:
                raise SystemExit(f"tampered plan {original!r} was not refused as expected:\n{result.stdout}\n{result.stderr}")
            if tree(project / "build") != published:
                raise SystemExit(f"tampered plan {original!r} changed the published plugin")
    finally:
        tamper_path.unlink()
        source_path.write_text(SITE_SOURCE, encoding="utf-8")


class WordPressSite:
    """A fresh WordPress 7.0/MySQL site from the repository's pinned images."""

    def __init__(self, project_name: str) -> None:
        self.compose = [
            "docker",
            "compose",
            "--project-name",
            project_name,
            "--file",
            str(COMPOSE_FILE),
            "--profile",
            "mysql",
        ]

    def __enter__(self) -> "WordPressSite":
        run(["python3", str(ROOT / "scripts/docker/check-image-lock.py")])
        self.down()
        run([*self.compose, "pull", "mysql", "wordpress-mysql"])
        run(["python3", str(ROOT / "scripts/wordpress/verify-distribution.py")])
        run([*self.compose, "up", "--detach", "--wait", "--wait-timeout", "180", "mysql", "wordpress-mysql"])
        command = " ".join(f"'{part}'" for part in [*self.compose, "exec", "--no-TTY", "wordpress-mysql"])
        run(["bash", "-c", f"source '{ROOT}/scripts/wordpress/wait-for-wordpress.sh' && wait_for_wordpress 120 {command}"])
        return self

    def __exit__(self, *_exception) -> None:
        self.down()

    def down(self) -> None:
        subprocess.run([*self.compose, "down", "--volumes", "--remove-orphans"], capture_output=True, check=False)

    def php(self, *arguments: str) -> object:
        result = run([*self.compose, "exec", "--no-TTY", "wordpress-mysql", "php", "-d", "display_errors=1", *arguments])
        return json.loads(result.stdout)

    def copy(self, source: Path, destination: str) -> None:
        run([*self.compose, "cp", str(source), f"wordpress-mysql:{destination}"])

    def port(self) -> int:
        address = run([*self.compose, "port", "wordpress-mysql", "80"]).stdout.strip()
        return int(address.rsplit(":", 1)[1])


class Browser:
    """One logged-in user: cookies by name, no redirects followed."""

    def __init__(self, port: int) -> None:
        self.port = port
        self.cookies: dict[str, str] = {}

    def request(self, method: str, path: str, form: list[tuple[str, str]] | None = None) -> tuple[int, str, str]:
        connection = http.client.HTTPConnection("127.0.0.1", self.port, timeout=30)
        headers = {"Host": "wordpresshx.test"}
        if self.cookies:
            headers["Cookie"] = "; ".join(f"{name}={value}" for name, value in self.cookies.items())
        body = None
        if form is not None:
            body = urllib.parse.urlencode(form)
            headers["Content-Type"] = "application/x-www-form-urlencoded"
        connection.request(method, path, body=body, headers=headers)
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
        return response.status, location, content

    def log_in(self, user: tuple[str, str]) -> None:
        self.request("GET", "/wp-login.php")
        status, _location, _content = self.request(
            "POST",
            "/wp-login.php",
            [
                ("log", user[0]),
                ("pwd", user[1]),
                ("wp-submit", "Log In"),
                ("redirect_to", "http://wordpresshx.test/wp-admin/"),
                ("testcookie", "1"),
            ],
        )
        if status != 302 or not any(name.startswith("wordpress_logged_in_") for name in self.cookies):
            raise SystemExit(f"{user[0]} could not log in: {status}")


def nonce(page: str) -> str:
    match = re.search(r'name="_wpnonce" value="([0-9a-f]+)"', page)
    if match is None:
        raise SystemExit("settings page has no Settings API nonce field")
    return match.group(1)


def save(browser: Browser, page_nonce: str, fields: list[tuple[str, str]]) -> tuple[int, str, str]:
    return browser.request(
        "POST",
        "/wp-admin/options.php",
        [
            ("option_page", SLUG),
            ("action", "update"),
            ("_wpnonce", page_nonce),
            ("_wp_http_referer", PAGE),
            *fields,
            ("submit", "Save Changes"),
        ],
    )


def require(condition: bool, message: str) -> None:
    if not condition:
        raise SystemExit(message)


def exercise(site: WordPressSite, plugin: Path) -> dict[str, object]:
    install = site.php("/opt/wordpresshx/install.php")
    require(install == {"freshInstall": True, "installed": True, "seed": "sdk-090"}, f"unexpected install: {install!r}")
    site.copy(plugin, f"/var/www/html/wp-content/plugins/{SLUG}")
    site.copy(ROOT / "compiler/wordpress/runtime/activate-plugin.php", "/opt/wordpresshx/activate-plugin.php")
    site.copy(ROOT / "scripts/scaffold/plugin-settings-wordpress.php", "/opt/wordpresshx/plugin-settings-wordpress.php")
    activation = site.php("/opt/wordpresshx/activate-plugin.php", f"{SLUG}/{SLUG}.php", "Greeting\\Settings\\Bootstrap")
    require(
        activation.get("active") is True and activation.get("booted") is True and activation.get("error") is None
        and activation.get("outputBytes") == 0,
        f"plugin did not activate cleanly: {activation!r}",
    )
    subscriber = site.php("/opt/wordpresshx/plugin-settings-wordpress.php", "subscriber", *SUBSCRIBER)
    require(subscriber == {"roles": ["subscriber"], "manageOptions": False}, f"unexpected subscriber: {subscriber!r}")

    def stored() -> object:
        return site.php("/opt/wordpresshx/plugin-settings-wordpress.php", "options", "greeting_settings_text", "greeting_settings_shout")

    admin = Browser(site.port())
    admin.log_in(ADMIN)

    # The administrator sees the page under Settings, with the title, the
    # Settings API form, and both fields at their registered defaults.
    status, _location, page = admin.request("GET", PAGE)
    require(status == 200, f"administrator got {status} for the settings page")
    require("<title>Greeting settings &lsaquo; WordPressHx SDK Harness &#8212; WordPress</title>" in page, "page title differs")
    require("<a href='options-general.php?page=greeting-settings'" in page and ">Greeting</a>" in page, "Settings menu entry is missing")
    require('<div class="wrap"><h1>Greeting settings</h1><form action="options.php" method="post">' in page, "page heading or form differs")
    require("<input type='hidden' name='option_page' value='greeting-settings' />" in page, "settings group field is missing")
    require('<input type="hidden" name="action" value="update" />' in page, "update action field is missing")
    require(text_field("") in page and checkbox_field(False) in page, "default fields differ")
    require(stored() == {"greeting_settings_text": None, "greeting_settings_shout": None}, "options exist before saving")

    # A valid save: options.php trims the text, the typed sanitizer keeps 40
    # characters, and the checked box is stored as "1".
    status, location, _content = save(
        admin,
        nonce(page),
        [("greeting_settings_text", "  Welcome to the WordPressHx greeting settings page  "), ("greeting_settings_shout", "1")],
    )
    require(status == 302 and location.endswith(PAGE + "&settings-updated=true"), f"valid save returned {status} {location}")
    require(
        stored() == {"greeting_settings_text": "Welcome to the WordPressHx greeting sett", "greeting_settings_shout": "1"},
        f"valid save stored {stored()!r}",
    )
    status, _location, page = admin.request("GET", PAGE + "&settings-updated=true")
    require(SAVED_NOTICE in page, "Settings saved. notice is missing")
    require(text_field("Welcome to the WordPressHx greeting sett") in page and checkbox_field(True) in page, "saved fields differ")

    # A forged nonce is refused before anything is stored.
    status, _location, content = save(admin, "0123456789", [("greeting_settings_text", "forged"), ("greeting_settings_shout", "1")])
    require(status == 403 and "The link you followed has expired." in content, f"invalid nonce returned {status}")
    require(stored()["greeting_settings_text"] == "Welcome to the WordPressHx greeting sett", "invalid nonce changed the option")

    # An array is not text: the stored text is kept and the page reports why.
    # The unchecked box (absent from the form) is stored as false, an empty string.
    status, _location, page = admin.request("GET", PAGE)
    status, location, _content = save(admin, nonce(page), [("greeting_settings_text[]", "array")])
    require(status == 302, f"array save returned {status}")
    require(
        stored() == {"greeting_settings_text": "Welcome to the WordPressHx greeting sett", "greeting_settings_shout": ""},
        f"array save stored {stored()!r}",
    )
    status, _location, page = admin.request("GET", PAGE + "&settings-updated=true")
    require(TEXT_ERROR in page and SAVED_NOTICE not in page, "settings error notice differs")
    require(checkbox_field(False) in page, "unchecked box still renders checked")

    # A hostile stored value renders escaped.
    status, location, _content = save(admin, nonce(page), [("greeting_settings_text", HOSTILE)])
    require(status == 302, f"hostile save returned {status}")
    require(stored()["greeting_settings_text"] == HOSTILE, f"hostile save stored {stored()!r}")
    status, _location, page = admin.request("GET", PAGE)
    require(text_field("&quot;&gt;&lt;script&gt;alert(1)&lt;/script&gt;") in page, "hostile value is not escaped by esc_attr")
    require("<script>alert(1)</script>" not in page, "hostile value reached the page unescaped")

    # A subscriber is refused the page and refused options.php.
    reader = Browser(site.port())
    reader.log_in(SUBSCRIBER)
    status, _location, content = reader.request("GET", PAGE)
    require(status == 403 and "Sorry, you are not allowed to access this page." in content, f"subscriber got {status} for the page")
    status, _location, content = reader.request(
        "POST",
        "/wp-admin/options.php",
        [("option_page", SLUG), ("action", "update"), ("_wpnonce", nonce(page)), ("greeting_settings_text", "subscriber")],
    )
    require(status == 403 and "You need a higher level of permission." in content, f"subscriber got {status} from options.php")
    require(stored()["greeting_settings_text"] == HOSTILE, "subscriber changed the option")

    # Outside the admin (here WP-CLI-style PHP, as for cron or REST code), the
    # setting is registered on init, so update_option still runs the typed
    # sanitizer. A non-text value keeps the stored value without calling
    # add_settings_error, which WordPress loads only in the admin.
    outside = site.php("/opt/wordpresshx/plugin-settings-wordpress.php", "update", "greeting_settings_text", '["array"]')
    require(outside == {"updated": False, "stored": HOSTILE, "settingsErrorsLoaded": False}, f"non-text update outside the admin: {outside!r}")
    outside = site.php(
        "/opt/wordpresshx/plugin-settings-wordpress.php",
        "update",
        "greeting_settings_text",
        json.dumps("Saved outside the admin by a scheduled task"),
    )
    require(
        outside == {"updated": True, "stored": "Saved outside the admin by a scheduled t", "settingsErrorsLoaded": False},
        f"text update outside the admin: {outside!r}",
    )

    return {
        "check": "wordpresshx-settings-page-wordpress-v1",
        "cases": [
            "administrator-sees-page",
            "valid-nonce-saves-sanitized-values",
            "invalid-nonce-refused",
            "non-text-value-kept-with-error",
            "hostile-value-escaped",
            "subscriber-refused-page",
            "subscriber-refused-options-php",
            "sanitizer-runs-outside-admin",
        ],
        "outcome": "passed",
        "tamperedPlansRefused": len(PLAN_TAMPERING),
    }


def main() -> None:
    if len(sys.argv) != 2:
        raise SystemExit("usage: test-plugin-settings.py <compiled-wphx-runtime>")
    runtime_root = Path(sys.argv[1])
    with tempfile.TemporaryDirectory(prefix="wordpresshx-settings-page-") as raw:
        plugin = build_plugin(runtime_root, Path(raw))
        with WordPressSite(f"wordpresshx-settings-{Path(raw).name[-8:].lower()}") as site:
            result = exercise(site, plugin)
    print(json.dumps(result, sort_keys=True))


if __name__ == "__main__":
    main()
