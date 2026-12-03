#!/usr/bin/env python3
"""Prove a Haxe-only plugin's typed REST routes and its plugin ZIP in real WordPress 7.0.

The test scaffolds a plugin project, declares three routes in Haxe, builds it
with wphx, and checks the generated registration PHP against hand-written
expectations. It checks the plugin ZIP that the build writes to
dist/typed-rest.zip: one top-level typed-rest/ folder holding exactly the
plugin's runtime files, in the fixed ZIP form, with no machine paths. A file
wphx does not own at that path stops the build, and files added by hand to the
build folder stay out of the ZIP. It then rewrites the compiler plan through a
project macro and checks that wphx refuses each tampered route.

Finally it installs the ZIP in the locked WordPress 7.0 image the way the
Plugins > Add New Plugin > Upload screen does, once with PclZip and once with
ZipArchive, activates it, and calls the routes over HTTP from this process, a
non-Haxe client, as anonymous, subscriber, and author users. It captures the
request that WordPress's plugin update check would send to WordPress.org and
checks that the plugin goes out with `Update URI: false`. It then deactivates
and deletes the plugin as the Plugins screen does, and checks that the files
and the routes are gone.

Every expected status code and JSON body is written by hand from the
WordPress 7.0 REST source: register_rest_route, WP_REST_Server::dispatch and
respond_to_request, WP_REST_Request::sanitize_params, rest_parse_request_arg,
rest_validate_integer_value_from_schema, rest_authorization_required_code, and
rest_convert_error_to_response. The install and removal expectations come from
Plugin_Upgrader::install, install_strings and check_package, unzip_file,
deactivate_plugins, and delete_plugins. The update check expectations come
from wp_update_plugins (wp-includes/update.php) and get_plugin_data.
"""

from __future__ import annotations

import base64
import getpass
import hashlib
import importlib.util
import json
import os
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.parse
import urllib.request
import zipfile
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
COMPOSE_FILE = ROOT / "docker/wordpress/compose.yml"
SLUG = "typed-rest"
BRIDGE = "Typed\\Rest\\PrivateBridge"
BOOTSTRAP = "Typed\\Rest\\Bootstrap"


def load_production_helpers():
    """Reuse the exact-Node runtime wrapper and tamper macro of the plugin production test."""
    spec = importlib.util.spec_from_file_location(
        "wordpresshx_plugin_production", ROOT / "scripts/scaffold/test-plugin-production.py"
    )
    assert spec is not None and spec.loader is not None
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


SITE_SOURCE = """package typed.rest;

import wordpresshx.WordPress;

/** Three GET routes; /todos and /items share one handler. */
final class Site {
\tpublic static final definition = WordPress.plugin({
\t\troutes: [
\t\t\tRest.get({
\t\t\t\tnamespace: "typed-rest/v1",
\t\t\t\tpath: "/todos/(?P<id>\\\\d+)",
\t\t\t\tpermission: Permission.Capability("edit_posts"),
\t\t\t\thandler: Todos.show
\t\t\t}),
\t\t\tRest.get({
\t\t\t\tnamespace: "typed-rest/v1",
\t\t\t\tpath: "/items/(?P<id>[^/]+)",
\t\t\t\tpermission: Permission.Public,
\t\t\t\thandler: Todos.show
\t\t\t}),
\t\t\tRest.get({
\t\t\t\tnamespace: "typed-rest/v1",
\t\t\t\tpath: "/greetings/(?P<name>[a-z-]+)",
\t\t\t\tpermission: Permission.Public,
\t\t\t\thandler: Todos.greet
\t\t\t})
\t\t]
\t});
}
"""

TODOS_SOURCE = """package typed.rest;

typedef Todo = {
\tfinal id:Int;
\tfinal title:String;
\tfinal done:Bool;
}

typedef Greeting = {
\tfinal message:String;
\tfinal length:Int;
}

final class Todos {
\tpublic static function show(id:Int):Todo {
\t\treturn {id: id, title: "Todo " + id, done: id % 2 == 0};
\t}

\tpublic static function greet(name:String):Greeting {
\t\treturn {message: "Hello, " + name + "!", length: name.length};
\t}
}
"""

# Hand-written: one removable rest_api_init registration that accepts no arguments.
EXPECTED_REGISTRATIONS = (
    "<?php\n\n"
    "declare(strict_types=1);\n\n"
    "\\add_action( 'rest_api_init', array( \\Typed\\Rest\\PrivateBridge::class, 'registerRestRoutes' ), 10, 0 );\n"
)

# Hand-written register_rest_route calls. Each route states its permission; an
# Int group is an integer argument bounded to the Haxe Int range; a String group
# is a string argument. PHP single-quoted strings keep \\d as \d.
EXPECTED_REGISTER_LINES = [
    "\t\t\\register_rest_route( 'typed-rest/v1', '/todos/(?P<id>\\\\d+)', array(",
    "\t\t\t'methods'             => \\WP_REST_Server::READABLE,",
    "\t\t\t'callback'            => array( self::class, 'show' ),",
    "\t\t\t'permission_callback' => array( self::class, 'can_edit_posts' ),",
    "\t\t\t'args'                => array(",
    "\t\t\t\t'id' => array(",
    "\t\t\t\t\t'type'    => 'integer',",
    "\t\t\t\t\t'minimum' => -2147483648,",
    "\t\t\t\t\t'maximum' => 2147483647,",
    "\t\t\t\t),",
    "\t\t\t),",
    "\t\t) );",
    "\t\t\\register_rest_route( 'typed-rest/v1', '/items/(?P<id>[^/]+)', array(",
    "\t\t\t'methods'             => \\WP_REST_Server::READABLE,",
    "\t\t\t'callback'            => array( self::class, 'show' ),",
    "\t\t\t'permission_callback' => '__return_true',",
    "\t\t\t'args'                => array(",
    "\t\t\t\t'id' => array(",
    "\t\t\t\t\t'type'    => 'integer',",
    "\t\t\t\t\t'minimum' => -2147483648,",
    "\t\t\t\t\t'maximum' => 2147483647,",
    "\t\t\t\t),",
    "\t\t\t),",
    "\t\t) );",
    "\t\t\\register_rest_route( 'typed-rest/v1', '/greetings/(?P<name>[a-z-]+)', array(",
    "\t\t\t'methods'             => \\WP_REST_Server::READABLE,",
    "\t\t\t'callback'            => array( self::class, 'greet' ),",
    "\t\t\t'permission_callback' => '__return_true',",
    "\t\t\t'args'                => array(",
    "\t\t\t\t'name' => array(",
    "\t\t\t\t\t'type' => 'string',",
    "\t\t\t\t),",
    "\t\t\t),",
    "\t\t) );",
]

# Hand-written adapter lines: a native WP_REST_Request parameter, an exact type
# check of each WordPress-converted argument, and an exact check of the record.
EXPECTED_ADAPTER_LINES = [
    "\tpublic static function show(\\WP_REST_Request $request) {",
    "\t\t$id = $request->get_url_params()['id'] ?? null;",
    "\t\tif ( \\is_int( $id ) && $id >= -2147483648 && $id <= 2147483647 ) {",
    "\t\t\tif ( \\is_int( $record['id'] ) && $record['id'] >= -2147483648 && $record['id'] <= 2147483647 && \\is_string( $record['title'] ) && \\is_bool( $record['done'] ) ) {",
    "\t\t\t\treturn new \\WP_REST_Response( $record, 200 );",
    "\t\treturn new \\WP_Error( 'rest_invalid_param', 'Invalid parameter(s): id', array(",
    "\tpublic static function greet(\\WP_REST_Request $request) {",
    "\t\tif ( \\is_string( $name ) && \\wp_is_valid_utf8( $name ) ) {",
    "\tpublic static function can_edit_posts(\\WP_REST_Request $request): bool {",
    "\t\tunset( $request );",
    "\t\treturn \\current_user_can( 'edit_posts' );",
]

# (text in the SDK-written plan, replacement, expected WPHX3301 message). The
# plan reader must reject each one even though Haxe typing succeeded.
ROUTE_TAMPERING = (
    ('"method":"GET"', '"method":"POST"', "plugin route method must be GET in this profile"),
    (
        '"namespace":"typed-rest/v1"',
        '"namespace":"/typed-rest/v1"',
        "plugin route namespace is not a lowercase plugin/version prefix",
    ),
    (
        '{"capability":"edit_posts","kind":"capability"}',
        '{"kind":"anyone"}',
        "plugin route permission must be public or capability",
    ),
    (
        '"capability":"edit_posts"',
        '"capability":"Edit Posts"',
        "plugin route capability is outside the WordPress capability alphabet",
    ),
    (
        '"path":"/items/(?P<id>[^/]+)"',
        '"path":"/items/(?P<item>[^/]+)"',
        "plugin route handler typed.rest.Todos.show parameter id has no named group in /items/(?P<item>[^/]+)",
    ),
    (
        '"path":"/items/(?P<id>[^/]+)"',
        '"path":"/todos/(?P<id>\\\\d+)"',
        "plugin REST route is duplicated",
    ),
    (
        '[{"name":"name","type":"String"}]',
        '[{"name":"name","type":"Bool"}]',
        "plugin route handler parameter must be Int or String",
    ),
    (
        '[{"name":"name","type":"String"}]',
        '[{"name":"request","type":"String"}]',
        "plugin route handler parameter name is reserved in the generated PHP adapter",
    ),
    (
        '"response":[{"name":"message","type":"String"},{"name":"length","type":"Int"}]',
        '"response":[]',
        "plugin route handler response record has no fields",
    ),
    (
        '[{"name":"name","type":"String"}]',
        '[{"name":"this","type":"String"}]',
        "plugin route handler parameter name is reserved in the generated PHP adapter",
    ),
    (
        '"methodName":"greet"',
        '"methodName":"registerRestRoutes"',
        "plugin route handler is not a closed Haxe static method identity",
    ),
)

FORBIDDEN = {"code": "rest_forbidden", "message": "Sorry, you are not allowed to do that."}
OUT_OF_BOUNDS = "id must be between -2147483648 (inclusive) and 2147483647 (inclusive)"

# (user or None, request path, extra query string, expected status, expected JSON
# body), hand-written from the WordPress 7.0 source named in the module docstring.
HTTP_CASES = (
    # The author role has edit_posts: the typed record as a JSON object.
    ("author", "/typed-rest/v1/todos/7", "", 200, {"id": 7, "title": "Todo 7", "done": False}),
    # A denied permission is 401 for a visitor and 403 for a logged-in user.
    (None, "/typed-rest/v1/todos/7", "", 401, {**FORBIDDEN, "data": {"status": 401}}),
    ("subscriber", "/typed-rest/v1/todos/7", "", 403, {**FORBIDDEN, "data": {"status": 403}}),
    # A value outside the Int range fails the integer schema before any permission check.
    *(
        (
            user,
            "/typed-rest/v1/todos/2147483648",
            "",
            400,
            {
                "code": "rest_invalid_param",
                "message": "Invalid parameter(s): id",
                "data": {
                    "status": 400,
                    "params": {"id": OUT_OF_BOUNDS},
                    "details": {"id": {"code": "rest_out_of_bounds", "message": OUT_OF_BOUNDS, "data": None}},
                },
            },
        )
        for user in ("author", None)
    ),
    # The \d+ pattern does not match text, so no route answers.
    (
        "author",
        "/typed-rest/v1/todos/seven",
        "",
        404,
        {"code": "rest_no_route", "message": "No route was found matching the URL and request method.", "data": {"status": 404}},
    ),
    # A public route shares the same handler; its pattern lets text reach the integer schema.
    (None, "/typed-rest/v1/items/12", "", 200, {"id": 12, "title": "Todo 12", "done": True}),
    # WP_REST_Request::get_param prefers the query string to the path; the
    # handler still receives the value its route pattern matched.
    (None, "/typed-rest/v1/items/12", "id=13", 200, {"id": 12, "title": "Todo 12", "done": True}),
    (
        None,
        "/typed-rest/v1/items/twelve",
        "",
        400,
        {
            "code": "rest_invalid_param",
            "message": "Invalid parameter(s): id",
            "data": {
                "status": 400,
                "params": {"id": "id is not of type integer."},
                "details": {
                    "id": {"code": "rest_invalid_type", "message": "id is not of type integer.", "data": {"param": "id"}}
                },
            },
        },
    ),
    # A String group reaches the handler as a string.
    (None, "/typed-rest/v1/greetings/ada-lovelace", "", 200, {"message": "Hello, ada-lovelace!", "length": 12}),
    (None, "/typed-rest/v1/greetings/ada-lovelace", "name=mallory", 200, {"message": "Hello, ada-lovelace!", "length": 12}),
)


def route_entry(callback: str, permission: object, args: dict[str, object]) -> list[dict[str, object]]:
    return [
        {
            "methods": {"GET": True},
            "callback": [BRIDGE, callback],
            "permission_callback": permission,
            "args": args,
        }
    ]


INT_ARGUMENT = {"id": {"type": "integer", "minimum": -2147483648, "maximum": 2147483647}}

# Hand-written: how WP_REST_Server::get_routes() reports the three registrations.
EXPECTED_ROUTES = {
    "registration": {"priority": 10, "acceptedArgs": 0},
    "routes": {
        "/typed-rest/v1/todos/(?P<id>\\d+)": route_entry("show", [BRIDGE, "can_edit_posts"], INT_ARGUMENT),
        "/typed-rest/v1/items/(?P<id>[^/]+)": route_entry("show", "__return_true", INT_ARGUMENT),
        "/typed-rest/v1/greetings/(?P<name>[a-z-]+)": route_entry("greet", "__return_true", {"name": {"type": "string"}}),
    },
    "wordpressVersion": "7.0",
}

# Hand-written: remove_action reports the removal, and the routes never register.
EXPECTED_REMOVAL = {"removed": True, "priorityAfterRemoval": False, "routes": []}

# Test harness only: the lane serves WordPress over plain HTTP on 127.0.0.1,
# where WordPress disables application passwords unless a site opts in.
APPLICATION_PASSWORDS_MU_PLUGIN = """<?php
add_filter( 'wp_is_application_passwords_available', '__return_true' );
"""


def check_generated(plugin: Path) -> None:
    assert (plugin / "includes/register-adapters.php").read_text() == EXPECTED_REGISTRATIONS
    bridge = (plugin / "includes/PrivateBridge.php").read_text()
    lines = bridge.splitlines()
    start = lines.index("\tpublic static function registerRestRoutes(): void {")
    assert lines[start + 1 : start + 1 + len(EXPECTED_REGISTER_LINES)] == EXPECTED_REGISTER_LINES, bridge
    assert lines[start + 1 + len(EXPECTED_REGISTER_LINES)] == "\t}", bridge
    for line in EXPECTED_ADAPTER_LINES:
        assert line in lines, line
    manifest = json.loads((plugin / "private/wordpresshx/runtime-manifest.v2.json").read_text())
    assert manifest["publicBoundary"]["adapterMethods"] == [
        "show(WP_REST_Request):WP_REST_Response|WP_Error",
        "greet(WP_REST_Request):WP_REST_Response|WP_Error",
        "can_edit_posts(WP_REST_Request):bool",
    ], manifest["publicBoundary"]


PACKAGE = Path("dist") / f"{SLUG}.zip"

# Hand-written: what the ZIP holds besides the private runtime classes. The
# main file carries the plugin header, includes/ is the public native PHP, and
# private/wordpresshx/ holds the private runtime with its class map and the
# inventory that ADR-018 places in every plugin.
EXPECTED_PACKAGE_FILES = (
    f"{SLUG}/includes/Bootstrap.php",
    f"{SLUG}/includes/PrivateBridge.php",
    f"{SLUG}/includes/autoload.php",
    f"{SLUG}/includes/register-adapters.php",
    f"{SLUG}/private/wordpresshx/classmap.php",
    f"{SLUG}/private/wordpresshx/runtime-manifest.v2.json",
    f"{SLUG}/{SLUG}.php",
)

# Files a developer or a tool may leave in the build folder. wphx does not own
# them, so they must stay out of the ZIP.
HAND_ADDED = {".DS_Store": b"Finder metadata\n", "notes.txt": b"release notes draft\n"}

STRAY_PACKAGE = b"a ZIP made by hand, not by wphx\n"


def tree_digests(root: Path, prefix: str = "") -> dict[str, str]:
    return {
        prefix + path.relative_to(root).as_posix(): hashlib.sha256(path.read_bytes()).hexdigest()
        for path in sorted(root.rglob("*"))
        if path.is_file()
    }


def refuse_unowned_package(runtime, project: Path) -> str:
    """A file wphx does not own at dist/<slug>.zip stops the build before anything is published."""
    stray = project / PACKAGE
    stray.parent.mkdir()
    stray.write_bytes(STRAY_PACKAGE)
    documents = runtime.command(project, "build", expected=5)
    diagnostic = next(value for value in documents if value.get("event") == "diagnostic")["payload"]["diagnostic"]
    assert diagnostic["code"] == "WPHX3306", diagnostic
    assert diagnostic["message"] == f"unowned destination already exists: {PACKAGE.as_posix()}", diagnostic
    assert diagnostic["source"]["path"] == PACKAGE.as_posix(), diagnostic
    assert diagnostic["remediations"] == [
        "Move or delete the file that wphx does not own at this path, then rerun; nothing was published."
    ], diagnostic
    assert stray.read_bytes() == STRAY_PACKAGE
    assert not (project / "build/wordpress/_GeneratedFiles.json").exists()
    stray.unlink()
    return diagnostic["code"]


def check_package(project: Path, plugin: Path, scratch: Path) -> dict[str, str]:
    """Check the ZIP against hand-written layout and format rules; return its files as path -> SHA-256."""
    for name, data in HAND_ADDED.items():
        assert (plugin / name).read_bytes() == data, name
    data = (project / PACKAGE).read_bytes()
    with zipfile.ZipFile(project / PACKAGE) as archive:
        assert archive.comment == b""
        infos = archive.infolist()
        names = [info.filename for info in infos]
        # Sorted, unique, files only, all below one top-level <slug>/ folder.
        assert names == sorted(set(names), key=lambda name: name.encode()), names
        assert all(name.startswith(f"{SLUG}/") and not name.endswith("/") for name in names), names
        for info in infos:
            # The fixed form from docs/architecture/build-and-dev-loop.md.
            assert info.compress_type == zipfile.ZIP_STORED, info
            assert info.date_time == (1980, 1, 1, 0, 0, 0), info
            assert info.create_system == 3 and info.external_attr >> 16 == 0o100644, info
            assert info.extra == b"" and info.comment == b"", info
            # Runtime files only: no dotfiles or .wphx state, maps, Haxe source, or tests.
            assert not any(segment.startswith(".") for segment in info.filename.split("/")), info.filename
            assert info.filename.endswith(".php") or info.filename.endswith("/runtime-manifest.v2.json"), info.filename
        private_prefix = load_production_helpers().expected_private_prefix(SLUG)[0].replace(".", "/")
        runtime_prefix = f"{SLUG}/private/wordpresshx/runtime/{private_prefix}/"
        runtime_classes = [name for name in names if name.startswith(runtime_prefix)]
        assert f"{runtime_prefix}typed/rest/Todos.php" in runtime_classes, names
        assert sorted(set(names) - set(runtime_classes)) == sorted(EXPECTED_PACKAGE_FILES), names
        packaged = {name: hashlib.sha256(archive.read(name)).hexdigest() for name in names}
    # The ZIP holds the published plugin folder byte for byte, without the hand-added files.
    published = tree_digests(plugin, f"{SLUG}/")
    for name in HAND_ADDED:
        del published[f"{SLUG}/{name}"]
    assert packaged == published
    # No machine paths or user names.
    for needle in (str(project), str(project.resolve()), str(scratch), str(scratch.resolve()), str(Path.home()), f"/{getpass.getuser()}/"):
        assert needle.encode() not in data, needle
    return {name.removeprefix(f"{SLUG}/"): digest for name, digest in packaged.items()}


def haxe_single_quoted(text: str) -> str:
    return text.replace("\\", "\\\\").replace("'", "\\'").replace("$", "$$")


def reject_tampered_routes(helpers, runtime, project: Path) -> int:
    """A project macro can rewrite the plan; wphx must refuse to emit PHP from a tampered route."""
    source_path = project / "src/typed/rest/Site.hx"
    tamper_path = project / "src/typed/rest/Tamper.hx"
    good_outputs = helpers.output_snapshot(project)
    tamper_path.write_text(helpers.TAMPER_MACRO.replace("package typed.news;", "package typed.rest;"))
    rejected = 0
    try:
        for original, replacement, message in ROUTE_TAMPERING:
            tampered = SITE_SOURCE.replace(
                "final class Site {",
                "@:build(typed.rest.Tamper.install('"
                + haxe_single_quoted(original)
                + "', '"
                + haxe_single_quoted(replacement)
                + "'))\nfinal class Site {",
            )
            source_path.write_text(tampered)
            documents = runtime.command(project, "build", expected=6)
            diagnostic = next(value for value in documents if value.get("event") == "diagnostic")
            assert diagnostic["payload"]["diagnostic"]["code"] == "WPHX3301", diagnostic
            assert diagnostic["payload"]["diagnostic"]["message"] == message, diagnostic
            assert helpers.output_snapshot(project) == good_outputs
            rejected += 1
    finally:
        tamper_path.unlink()
        source_path.write_text(SITE_SOURCE)
    return rejected


class WordPressLane:
    def __init__(self) -> None:
        self.compose = [
            "docker",
            "compose",
            "--project-name",
            f"wordpresshx-rest-{os.getpid()}",
            "--file",
            str(COMPOSE_FILE),
            "--profile",
            "mariadb",
        ]

    def run(self, *arguments: str, capture: bool = True) -> str:
        result = subprocess.run(
            [*self.compose, *arguments],
            check=False,
            text=True,
            stdout=subprocess.PIPE if capture else sys.stderr,
            stderr=sys.stderr,
        )
        if result.returncode != 0:
            raise AssertionError(f"docker compose {' '.join(arguments)} exited {result.returncode}")
        return result.stdout if capture else ""

    def php(self, *arguments: str) -> dict[str, object]:
        output = self.run("exec", "--no-TTY", "wordpress-mariadb", "php", *arguments)
        lines = output.splitlines()
        assert len(lines) == 1, output
        return json.loads(lines[0])

    def as_web_server(self, *arguments: str) -> tuple[str, dict[str, object]]:
        """Run plugin-zip-wordpress.php as www-data; return the HTML it printed and its JSON."""
        output = self.run(
            "exec", "--no-TTY", "--user", "www-data", "wordpress-mariadb", "php", "/opt/wordpresshx/plugin-zip-wordpress.php", *arguments
        )
        html, _, last = output.rstrip("\n").rpartition("\n")
        return html, json.loads(last)

    def down(self) -> None:
        subprocess.run([*self.compose, "down", "--volumes", "--remove-orphans"], check=False, stdout=sys.stderr, stderr=sys.stderr)

    def start(self, package: Path, scratch: Path) -> str:
        subprocess.run([sys.executable, str(ROOT / "scripts/docker/check-image-lock.py")], check=True, stdout=sys.stderr)
        self.down()
        self.run("pull", "mariadb", "wordpress-mariadb", capture=False)
        subprocess.run([sys.executable, str(ROOT / "scripts/wordpress/verify-distribution.py")], check=True, stdout=sys.stderr)
        self.run("up", "--detach", "--wait", "--wait-timeout", "180", "mariadb", "wordpress-mariadb", capture=False)
        exec_prefix = " ".join(f"'{part}'" for part in [*self.compose, "exec", "--no-TTY", "wordpress-mariadb"])
        subprocess.run(
            ["bash", "-c", f"source '{ROOT}/scripts/wordpress/wait-for-wordpress.sh' && wait_for_wordpress 90 {exec_prefix}"],
            check=True,
        )
        install = self.php("/opt/wordpresshx/install.php")
        assert install == {"freshInstall": True, "installed": True, "seed": "sdk-090"}, install
        self.run("cp", str(package), f"wordpress-mariadb:/opt/wordpresshx/{SLUG}.zip", capture=False)
        self.run("cp", str(ROOT / "scripts/scaffold/plugin-zip-wordpress.php"), "wordpress-mariadb:/opt/wordpresshx/plugin-zip-wordpress.php", capture=False)
        self.run("cp", str(ROOT / "compiler/wordpress/runtime/activate-plugin.php"), "wordpress-mariadb:/opt/wordpresshx/activate-plugin.php", capture=False)
        self.run("cp", str(ROOT / "scripts/scaffold/plugin-rest-wordpress.php"), "wordpress-mariadb:/opt/wordpresshx/plugin-rest-wordpress.php", capture=False)
        mu_plugin = scratch / "wordpresshx-rest-lane.php"
        mu_plugin.write_text(APPLICATION_PASSWORDS_MU_PLUGIN)
        self.run("exec", "--no-TTY", "wordpress-mariadb", "mkdir", "-p", "/var/www/html/wp-content/mu-plugins", capture=False)
        self.run("cp", str(mu_plugin), "wordpress-mariadb:/var/www/html/wp-content/mu-plugins/wordpresshx-rest-lane.php", capture=False)
        address = self.run("port", "wordpress-mariadb", "80").strip().splitlines()[-1]
        host, port = address.rsplit(":", 1)
        assert host in {"127.0.0.1", "0.0.0.0"}, address
        return f"http://127.0.0.1:{port}"


# Hand-written from Plugin_Upgrader::install_strings: the message the upload
# screen shows after a successful install.
INSTALLED_MESSAGE = "<p>Plugin installed successfully.</p>"


def install_package(lane: WordPressLane, unzip: str, files: dict[str, str]) -> dict[str, object]:
    html, installed = lane.as_web_server("install", f"/opt/wordpresshx/{SLUG}.zip", unzip)
    assert INSTALLED_MESSAGE in html, html
    assert installed == {
        "canUploadPlugins": True,
        "error": None,
        # The installed folder holds exactly the ZIP's files, byte for byte.
        "files": files,
        # get_plugins() reads the name from the main file's plugin header.
        "name": "Typed Rest",
        "pclZipLoaded": unzip == "pclzip",
        # WordPress names the plugin folder after the ZIP's single top-level folder.
        "plugin": f"{SLUG}/{SLUG}.php",
        "result": True,
        "zipArchiveAvailable": True,
    }, (unzip, installed)
    return {"unzip": unzip, "files": len(files)}


# Hand-written from wp_update_plugins in WordPress 7.0: one POST to the
# WordPress.org plugin update check (https when the site supports SSL),
# listing every installed plugin with the headers that get_plugin_data()
# reads, and the active plugins. WordPress 7.0 does not leave a plugin with an
# Update URI out of this request: WordPress.org reads its UpdateURI field and
# returns no update for a plugin whose Update URI is not its own
# wordpress.org page (WordPress 5.8 Update URI dev note). The bundled Hello
# Dolly is a WordPress.org directory plugin without the header: the control.
UPDATE_CHECK_REQUESTS = [{"method": "POST", "url": "https://api.wordpress.org/plugins/update-check/1.1/"}]
UPDATE_CHECK_PLUGINS = ["akismet/akismet.php", "hello.php", f"{SLUG}/{SLUG}.php"]
UPDATE_CHECK_ENTRY = {
    "Name": "Typed Rest",
    "PluginURI": "",
    "Version": "0.0.0",
    "Description": "Typed Rest generated by WordPressHx.",
    "Author": "WordPressHx project",
    "AuthorURI": "",
    "TextDomain": SLUG,
    "DomainPath": "/languages",
    "Network": False,
    "RequiresWP": "7.0",
    "RequiresPHP": "7.4",
    "UpdateURI": "false",
    "RequiresPlugins": "",
    "Title": "Typed Rest",
    "AuthorName": "WordPressHx project",
}


def check_update_request(lane: WordPressLane) -> dict[str, object]:
    html, update_check = lane.as_web_server("update-check")
    assert html == "", html
    assert update_check["requests"] == UPDATE_CHECK_REQUESTS, update_check["requests"]
    sent = update_check["sent"]
    assert sorted(sent["plugins"]) == UPDATE_CHECK_PLUGINS, sorted(sent["plugins"])
    assert sent["active"] == [f"{SLUG}/{SLUG}.php"], sent["active"]
    assert sent["plugins"][f"{SLUG}/{SLUG}.php"] == UPDATE_CHECK_ENTRY, sent["plugins"][f"{SLUG}/{SLUG}.php"]
    control = sent["plugins"]["hello.php"]
    assert (control["Name"], control["UpdateURI"]) == ("Hello Dolly", ""), control
    return {"plugin": "false", "control": "hello.php"}


def remove_plugin(lane: WordPressLane, was_active: bool) -> None:
    _, removed = lane.as_web_server("remove", f"{SLUG}/{SLUG}.php")
    assert removed == {
        "activeAfterDeactivate": False,
        "activeBefore": was_active,
        "canDeletePlugins": True,
        "deleted": True,
        "directoryExists": False,
        "error": None,
        "listed": False,
        "outputBytes": 0,
    }, removed


def request(base_url: str, path: str, query: str, credentials: dict[str, str] | None) -> tuple[int, str, object]:
    url = base_url + "/?rest_route=" + urllib.parse.quote(path, safe="/") + ("&" + query if query else "")
    headers = {"Accept": "application/json"}
    if credentials is not None:
        token = base64.b64encode(f"{credentials['login']}:{credentials['password']}".encode()).decode()
        headers["Authorization"] = "Basic " + token
    try:
        with urllib.request.urlopen(urllib.request.Request(url, headers=headers), timeout=30) as response:
            status, content_type, body = response.status, response.headers.get("Content-Type", ""), response.read()
    except urllib.error.HTTPError as error:
        status, content_type, body = error.code, error.headers.get("Content-Type", ""), error.read()
    return status, content_type, json.loads(body)


def exercise_wordpress(package: Path, files: dict[str, str], scratch: Path) -> dict[str, object]:
    lane = WordPressLane()
    try:
        base_url = lane.start(package, scratch)
        # A host without the PHP zip extension extracts with PclZip.
        installs = [install_package(lane, "pclzip", files)]
        remove_plugin(lane, was_active=False)
        installs.append(install_package(lane, "ziparchive", files))
        activation = lane.php("/opt/wordpresshx/activate-plugin.php", f"{SLUG}/{SLUG}.php", BOOTSTRAP)
        assert activation.get("error") is None and activation.get("outputBytes") == 0, activation
        assert activation.get("active") is True and activation.get("booted") is True, activation
        update_uri = check_update_request(lane)
        users = lane.php("/opt/wordpresshx/plugin-rest-wordpress.php", "users", BRIDGE)
        # WordPress roles: an author can edit_posts, a subscriber cannot.
        assert users["author"]["canEditPosts"] is True and users["subscriber"]["canEditPosts"] is False, users
        routes = lane.php("/opt/wordpresshx/plugin-rest-wordpress.php", "routes", BRIDGE)
        assert routes == EXPECTED_ROUTES, json.dumps(routes, indent=2)
        removal = lane.php("/opt/wordpresshx/plugin-rest-wordpress.php", "removal", BRIDGE)
        assert removal == EXPECTED_REMOVAL, removal
        observed = []
        for user, path, query, expected_status, expected_body in HTTP_CASES:
            credentials = None if user is None else users[user]
            status, content_type, body = request(base_url, path, query, credentials)
            assert (status, body) == (expected_status, expected_body), (user, path, query, status, body)
            assert content_type.startswith("application/json"), (path, content_type)
            observed.append({"user": user or "anonymous", "path": path + ("?" + query if query else ""), "status": status})
        # Deactivate and delete as the Plugins screen does; the routes go with the plugin.
        remove_plugin(lane, was_active=True)
        status, _, body = request(base_url, "/typed-rest/v1/greetings/ada-lovelace", "", None)
        assert (status, body) == (
            404,
            {"code": "rest_no_route", "message": "No route was found matching the URL and request method.", "data": {"status": 404}},
        ), (status, body)
        return {
            "wordpress": routes["wordpressVersion"],
            "installs": installs,
            "updateUri": update_uri,
            "requests": observed,
            "removal": "deactivated-deleted-routes-gone",
        }
    finally:
        lane.down()


def run(runtime_root: Path) -> dict[str, object]:
    helpers = load_production_helpers()
    runtime = helpers.Runtime(runtime_root, helpers.exact_environment())
    with tempfile.TemporaryDirectory(prefix="wordpresshx-rest-") as raw:
        parent = Path(raw)
        runtime.scaffold(["new", "plugin", SLUG, "--project", str(parent)])
        project = parent / SLUG
        (project / "src/typed/rest/Site.hx").write_text(SITE_SOURCE)
        (project / "src/typed/rest/Todos.hx").write_text(TODOS_SOURCE)
        plugin = project / "build/wordpress" / SLUG
        plugin.mkdir(parents=True)
        for name, data in HAND_ADDED.items():
            (plugin / name).write_bytes(data)
        unowned = refuse_unowned_package(runtime, project)
        runtime.command(project, "build")
        check_generated(plugin)
        files = check_package(project, plugin, parent)
        package_bytes = (project / PACKAGE).read_bytes()
        rejected = reject_tampered_routes(helpers, runtime, project)
        # Packaging the same project again gives the same bytes.
        runtime.command(project, "build")
        assert (project / PACKAGE).read_bytes() == package_bytes
        started = time.monotonic()
        wordpress = exercise_wordpress(project / PACKAGE, files, parent)
        return {
            "check": "wordpresshx-rest-route-v1",
            "package": {"path": PACKAGE.as_posix(), "files": len(files), "rebuild": "byte-identical", "unownedPackagePath": unowned},
            "rejectedTamperedPlans": rejected,
            "wordpress": wordpress,
            "wordpressSeconds": round(time.monotonic() - started),
            "outcome": "passed",
        }


def main() -> None:
    if len(sys.argv) != 2:
        raise SystemExit("usage: test-plugin-rest.py <compiled-runtime-root>")
    print(json.dumps(run(Path(sys.argv[1])), sort_keys=True, separators=(",", ":")))


if __name__ == "__main__":
    main()
