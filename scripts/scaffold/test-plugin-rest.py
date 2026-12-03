#!/usr/bin/env python3
"""Prove a Haxe-only plugin's typed REST routes in real WordPress 7.0.

The test scaffolds a plugin project, declares three routes in Haxe, builds it
with wphx, and checks the generated registration PHP against hand-written
expectations. It then rewrites the compiler plan through a project macro and
checks that wphx refuses each tampered route. Finally it installs the plugin
in the locked WordPress 7.0 image and calls the routes over HTTP from this
process, a non-Haxe client, as anonymous, subscriber, and author users.

Every expected status code and JSON body is written by hand from the
WordPress 7.0 REST source: register_rest_route, WP_REST_Server::dispatch and
respond_to_request, WP_REST_Request::sanitize_params, rest_parse_request_arg,
rest_validate_integer_value_from_schema, rest_authorization_required_code, and
rest_convert_error_to_response.
"""

from __future__ import annotations

import base64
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

    def down(self) -> None:
        subprocess.run([*self.compose, "down", "--volumes", "--remove-orphans"], check=False, stdout=sys.stderr, stderr=sys.stderr)

    def start(self, plugin: Path, scratch: Path) -> str:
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
        self.run("cp", str(plugin), f"wordpress-mariadb:/var/www/html/wp-content/plugins/{SLUG}", capture=False)
        self.run("cp", str(ROOT / "compiler/wordpress/runtime/activate-plugin.php"), "wordpress-mariadb:/opt/wordpresshx/activate-plugin.php", capture=False)
        self.run("cp", str(ROOT / "scripts/scaffold/plugin-rest-wordpress.php"), "wordpress-mariadb:/opt/wordpresshx/plugin-rest-wordpress.php", capture=False)
        mu_plugin = scratch / "wordpresshx-rest-lane.php"
        mu_plugin.write_text(APPLICATION_PASSWORDS_MU_PLUGIN)
        self.run("exec", "--no-TTY", "wordpress-mariadb", "mkdir", "-p", "/var/www/html/wp-content/mu-plugins", capture=False)
        self.run("cp", str(mu_plugin), "wordpress-mariadb:/var/www/html/wp-content/mu-plugins/wordpresshx-rest-lane.php", capture=False)
        activation = self.php("/opt/wordpresshx/activate-plugin.php", f"{SLUG}/{SLUG}.php", BOOTSTRAP)
        assert activation.get("error") is None and activation.get("outputBytes") == 0, activation
        assert activation.get("active") is True and activation.get("booted") is True, activation
        address = self.run("port", "wordpress-mariadb", "80").strip().splitlines()[-1]
        host, port = address.rsplit(":", 1)
        assert host in {"127.0.0.1", "0.0.0.0"}, address
        return f"http://127.0.0.1:{port}"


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


def exercise_wordpress(plugin: Path, scratch: Path) -> dict[str, object]:
    lane = WordPressLane()
    try:
        base_url = lane.start(plugin, scratch)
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
        return {"wordpress": routes["wordpressVersion"], "requests": observed}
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
        runtime.command(project, "build")
        plugin = project / "build/wordpress" / SLUG
        check_generated(plugin)
        rejected = reject_tampered_routes(helpers, runtime, project)
        started = time.monotonic()
        wordpress = exercise_wordpress(plugin, parent)
        return {
            "check": "wordpresshx-rest-route-v1",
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
