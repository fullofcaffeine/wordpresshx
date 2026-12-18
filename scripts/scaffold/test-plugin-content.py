#!/usr/bin/env python3
"""A Haxe-only custom post type with typed post meta, built by wphx and used in real WordPress 7.0.

The plugin source is Haxe only: a WordPress.plugin declaration with one post
type from the post type class Task, whose three fields are its post meta (a
String with a label, a Bool and an Int), a typed sanitize method for the
String, and a capability that writing the Int needs. The compiled wphx CLI
given as the first argument builds it; this script checks the generated
registration, installs the plugin on a fresh checksum-pinned WordPress
7.0/MySQL site with pretty permalinks, activates it, and then:

- reads the registered post type and meta back through WordPress's own
  registries, and the stored rewrite rules after activation;
- creates, changes and reads a task with its meta through the core REST API
  as a contributor, a second contributor, an editor, an administrator, a
  subscriber and an anonymous visitor, and reads the REST schema of the meta;
- writes meta as other PHP code would, with add_post_meta and
  update_post_meta, and asks map_meta_cap who may write each value;
- opens the task's URL and the archive on the public site;
- deactivates the plugin and checks that the type and its URLs are gone.

Every expected value below is written by hand from the declaration and
WordPress 7.0 behavior: register_post_type and get_post_type_labels fill
the labels that the declaration leaves out (menu_name is name), add
'custom-fields' support only when asked, and keep rest_base false when none
is given (the REST controller then uses the post type name);
register_meta's auth callback is the only answer for a protected key
(map_meta_cap also requires edit_post on the post itself); the REST API
validates a meta value against its schema before it writes
(rest_validate_value_from_schema: 'rest_invalid_type', 'rest_out_of_bounds')
and refuses a write that map_meta_cap refuses with 'rest_cannot_update',
"Sorry, you are not allowed to edit the %s custom field.", or, when the user
may not edit the post at all, 'rest_cannot_edit', "Sorry, you are not
allowed to edit this post.", answering 401 to a visitor and 403 to a user;
a null value deletes the stored row, so the default reads again;
add_post_meta passes a value through sanitize_meta once, and WordPress
stores true as "1" and false as "".
"""

from __future__ import annotations

import base64
import http.client
import json
import subprocess
import sys
import tempfile
import urllib.error
import urllib.parse
import urllib.request
from importlib import import_module
from pathlib import Path

SCRIPT_DIRECTORY = Path(__file__).resolve().parent
sys.path.insert(0, str(SCRIPT_DIRECTORY))
plugin_blocks = import_module("test-plugin-blocks")
settings_lane = import_module("test-plugin-settings")

ROOT = Path(__file__).resolve().parents[2]
SLUG = "task-board"
PLUGIN = f"{SLUG}/{SLUG}.php"
BRIDGE = "Task\\Board\\PrivateBridge"
BOOTSTRAP = "Task\\Board\\Bootstrap"
POST_TYPE = "task_board_task"
PROBE = "/opt/wordpresshx/plugin-content-wordpress.php"

SITE_SOURCE = """package task.board;

import wordpresshx.WordPress;

/** A task board: one post type whose fields are its post meta. */
final class Site {
\tpublic static final definition = WordPress.plugin({
\t\tpostTypes: [
\t\t\tPostTypes.of(Task, {
\t\t\t\tplural: "Tasks",
\t\t\t\tmenuIcon: "list-view",
\t\t\t\thasArchive: true,
\t\t\t\tsanitize: {due: Tasks.cleanDue},
\t\t\t\tauth: {estimate: ManageOptions}
\t\t\t})
\t\t]
\t});
}
"""

TASK_SOURCE = """package task.board;

/** A task, the post type `task_board_task`; each field is one of its post meta values. */
@:structInit final class Task {
\t@:label("Due date") public final due = "";
\tpublic final done = false;
\tpublic final estimate = 1;
}
"""

TASKS_SOURCE = """package task.board;

/** What WordPress calls for the task meta. */
final class Tasks {
\t/** The due date without spaces at either end; applied to its own result it changes nothing. */
\tpublic static function cleanDue(value:String):String {
\t\treturn StringTools.trim(value);
\t}
}
"""

# Test harness only: the lane serves WordPress over plain HTTP on 127.0.0.1,
# where WordPress disables application passwords unless a site opts in.
APPLICATION_PASSWORDS_MU_PLUGIN = """<?php
add_filter( 'wp_is_application_passwords_available', '__return_true' );
"""

LABELS = {
    "name": "Tasks",
    "singular_name": "Task",
    "add_new_item": "Add Task",
    "not_found": "No tasks found.",
    "all_items": "All Tasks",
    "menu_name": "Tasks",
}

INT_SCHEMA = {"schema": {"minimum": -2147483648, "maximum": 2147483647}}


def registered_meta(meta_type: str, label: str, default: object, show_in_rest: object) -> dict[str, object]:
    return {
        "type": meta_type,
        "label": label,
        "single": True,
        "default": default,
        "showInRest": show_in_rest,
        "sanitize": 10,
        "auth": 10,
        "protected": True,
    }


EXPECTED_REGISTERED = {
    "wordpressVersion": "7.0",
    "registration": 10,
    "postType": {
        "public": True,
        "hierarchical": False,
        "showInRest": True,
        "restBase": False,
        "hasArchive": True,
        # WP_Post_Type fills the rewrite defaults: with_front, pages, feeds from has_archive, EP_PERMALINK.
        "rewrite": {"slug": "task", "with_front": True, "pages": True, "feeds": True, "ep_mask": 1},
        "menuIcon": "dashicons-list-view",
        "capabilityType": "post",
        "mapMetaCap": True,
        # WP_Post_Type::add_supports adds 'autosave' to a type that supports 'editor'.
        "supports": ["title", "editor", "custom-fields", "autosave"],
        "labels": LABELS,
    },
    "meta": {
        "_task_board_due": registered_meta("string", "Due date", "", True),
        "_task_board_done": registered_meta("boolean", "Done", False, True),
        "_task_board_estimate": registered_meta("integer", "Estimate", 1, INT_SCHEMA),
    },
}

# Two of the rules WP_Rewrite writes for the permastruct task/%task_board_task%
# with an archive: the archive and one task (with an optional page number).
EXPECTED_RULES = {
    "task/?$": f"index.php?post_type={POST_TYPE}",
    "task/([^/]+)(?:/([0-9]+))?/?$": f"index.php?{POST_TYPE}=$matches[1]&page=$matches[2]",
}

# The REST schema of each meta value, as WP_REST_Meta_Fields builds it from
# the registration: the type, the label as its title, the default, and an
# Int's range.
EXPECTED_SCHEMA = {
    "_task_board_due": {"type": "string", "title": "Due date", "default": ""},
    "_task_board_done": {"type": "boolean", "title": "Done", "default": False},
    "_task_board_estimate": {"type": "integer", "title": "Estimate", "default": 1, "minimum": -2147483648, "maximum": 2147483647},
}

CANNOT_EDIT_POST = {"code": "rest_cannot_edit", "message": "Sorry, you are not allowed to edit this post."}
CANNOT_UPDATE_ESTIMATE = {"code": "rest_cannot_update", "message": "Sorry, you are not allowed to edit the _task_board_estimate custom field."}
CANNOT_DELETE_ESTIMATE = {"code": "rest_cannot_delete", "message": "Sorry, you are not allowed to edit the _task_board_estimate custom field."}


def meta(due: str, done: bool, estimate: int) -> dict[str, object]:
    return {"_task_board_due": due, "_task_board_done": done, "_task_board_estimate": estimate}


def stored(raw: str) -> dict[str, str]:
    return {"raw": raw, "type": "string"}


def reported(key: str, field: str, kind: str) -> list[dict[str, str]]:
    return [
        {
            "function": f"Task\\Board\\PrivateBridge::meta_sanitize_{POST_TYPE}_{field}",
            # doing_it_wrong_run passes the message as the caller wrote it.
            "message": f"Task Board (task-board): the post meta {key} of the post type {POST_TYPE} was given a value that is not {kind}; its"
            " default was stored.",
        }
    ]


INT_KIND = "an Int from -2147483648 to 2147483647"

# What add_post_meta stores, and what the generated sanitize callback reports.
EXPECTED_WRITES = {
    # The Haxe method trims the text.
    "dueText": {"added": True, "stored": stored("2027-01-15"), "doingItWrong": []},
    "dueArray": {"added": True, "stored": stored(""), "doingItWrong": reported("_task_board_due", "due", "text")},
    "dueNumber": {"added": True, "stored": stored(""), "doingItWrong": reported("_task_board_due", "due", "text")},
    # A Bool is stored as '1' or '0', which the REST schema accepts, so a null reset works.
    "doneTrue": {"added": True, "stored": stored("1"), "doingItWrong": []},
    "doneStoredOne": {"added": True, "stored": stored("1"), "doingItWrong": []},
    "doneZeroText": {"added": True, "stored": stored("0"), "doingItWrong": []},
    "doneYes": {"added": True, "stored": stored("0"), "doingItWrong": reported("_task_board_done", "done", "a Bool")},
    "estimateInt": {"added": True, "stored": stored("8"), "doingItWrong": []},
    "estimateText": {"added": True, "stored": stored("13"), "doingItWrong": []},
    "estimateNegativeText": {"added": True, "stored": stored("-3"), "doingItWrong": []},
    "estimatePadded": {"added": True, "stored": stored("1"), "doingItWrong": reported("_task_board_estimate", "estimate", INT_KIND)},
    "estimateWide": {"added": True, "stored": stored("1"), "doingItWrong": reported("_task_board_estimate", "estimate", INT_KIND)},
    "estimateFloat": {"added": True, "stored": stored("1"), "doingItWrong": reported("_task_board_estimate", "estimate", INT_KIND)},
    "estimateUpdatedWrong": {"added": True, "stored": stored("1"), "doingItWrong": reported("_task_board_estimate", "estimate", INT_KIND)},
}


def allowed(due: bool, done: bool, estimate: bool) -> dict[str, dict[str, bool]]:
    def each(value: bool) -> dict[str, bool]:
        return {"add_post_meta": value, "edit_post_meta": value, "delete_post_meta": value}

    return {"_task_board_due": each(due), "_task_board_done": each(done), "_task_board_estimate": each(estimate)}


# Who may write each meta value of the writer's task, now published: whoever
# may edit the post, and for estimate only with manage_options. A contributor
# may not edit a published post, not even the one they wrote.
EXPECTED_CAN = {
    "wordpresshx_admin": allowed(True, True, True),
    "wordpresshx_editor": allowed(True, True, False),
    "wordpresshx_writer": allowed(False, False, False),
    "wordpresshx_other": allowed(False, False, False),
    "wordpresshx_subscriber": allowed(False, False, False),
}


# A project macro can rewrite the plan after WordPress.plugin wrote it, so wphx
# checks the post types again before it emits PHP (PluginPlanReader). Each
# rewrite breaks one rule that protects a site: the REST API needs
# custom-fields to show the meta, an auth capability that every user has
# would let any editor of the post write the value, a key that WordPress
# itself uses, a post type of WordPress itself, a sanitize method whose
# type is not the value's, and the values below. (text in the plan,
# replacement, refusal)
PLAN_TAMPERING = (
    (
        '"custom-fields"',
        '"excerpt"',
        "plugin post type task.board.Task has post meta but does not support custom-fields, without which WordPress leaves the meta "
        "out of its REST API",
    ),
    (
        '"capability":"manage_options"',
        '"capability":"exist"',
        "plugin post type task.board.Task meta estimate capability exist is not one that some users have without an object",
    ),
    (
        '"key":"_task_board_due"',
        '"key":"_thumbnail_id"',
        "plugin post type task.board.Task meta due key _thumbnail_id is not a unique meta key that WordPress does not use itself",
    ),
    (
        '"name":"task_board_task"',
        '"name":"post"',
        "plugin post type task.board.Task name post is not a unique post type name that WordPress accepts and does not use itself",
    ),
    (
        '"kind":{"default":"","type":"string"}',
        '"kind":{"default":false,"type":"boolean"}',
        "plugin post type task.board.Task meta due sanitize callback task.board.Tasks.cleanDue must accept and return the meta type",
    ),
    # Values that the generated PHP prints as they are: the URL slug, the
    # menu icon, the names and labels, the derived name and key, and the
    # editor features.
    ('"slug":"task"', '"slug":"tasks"', "plugin post type task.board.Task URL slug tasks is not the unique one its class gives"),
    ('"menuIcon":"list-view"', '"menuIcon":"dashicons-list-view"', "plugin post type task.board.Task menu icon is not a Dashicons name"),
    (
        '"plural":"Tasks"',
        '"plural":"<b>Tasks</b>"',
        "plugin post type task.board.Task singular or plural is outside the plain-text alphabet WordPress prints as HTML",
    ),
    (
        '"label":"Due date"',
        '"label":"<b>Due</b>"',
        "plugin post type task.board.Task meta due label is outside the plain-text alphabet WordPress prints as HTML",
    ),
    (
        '"supports":["title","editor","custom-fields"]',
        '"supports":["title","title","custom-fields"]',
        "plugin post type task.board.Task supports title twice",
    ),
    ('"name":"task_board_task"', '"name":"task_board_job"', "plugin post type task.board.Task name task_board_job is not the one its class gives"),
    (
        '"key":"_task_board_done"',
        '"key":"_task_board_other"',
        "plugin post type task.board.Task meta done key _task_board_other is not the one its field gives",
    ),
    # PHP method names ignore case: dUe would share the generated methods of due.
    (
        '"field":"done"',
        '"field":"dUe"',
        "plugin post type task.board.Task meta dUe is not a camelCase field name of letters that is unique in any letter case",
    ),
)


def reject_tampered_plans(cli: list[str], project: Path) -> int:
    """Build once per rewrite; each build must stop with its refusal and leave the published plugin as it was."""
    source_path = project / "src/task/board/Site.hx"
    tamper_path = project / "src/task/board/Tamper.hx"
    published = settings_lane.tree(project / "build")
    tamper_path.write_text(settings_lane.TAMPER_MACRO.replace("package greeting.settings;", "package task.board;"), encoding="utf-8")
    try:
        for original, replacement, message in PLAN_TAMPERING:
            build = f"@:build(task.board.Tamper.install('{original}', '{replacement}'))\n"
            source_path.write_text(SITE_SOURCE.replace("final class Site {", build + "final class Site {"), encoding="utf-8")
            result = subprocess.run([*cli, "build", "--project", str(project), "--json"], text=True, capture_output=True, check=False)
            diagnostics = [
                event["payload"]["diagnostic"] for event in map(json.loads, result.stdout.splitlines()) if event.get("event") == "diagnostic"
            ]
            require(
                result.returncode == 6 and [(item["code"], item["message"]) for item in diagnostics] == [("WPHX3301", message)],
                f"the rewritten plan {original} -> {replacement} was not refused as expected:\n{result.stdout}\n{result.stderr}",
            )
            require(settings_lane.tree(project / "build") == published, f"the rewritten plan {original} -> {replacement} changed the plugin")
    finally:
        tamper_path.unlink()
        source_path.write_text(SITE_SOURCE, encoding="utf-8")
    return len(PLAN_TAMPERING)


def answers(due: bool, done: bool, estimate: bool) -> dict[str, dict[str, bool]]:
    def each(value: bool) -> dict[str, bool]:
        return {"allowedSoFar": value, "refusedSoFar": value}

    return {"_task_board_due": each(due), "_task_board_done": each(done), "_task_board_estimate": each(estimate)}


# What the generated auth callbacks answer when map_meta_cap's filter calls
# them for the published task, with $allowed true and false: the same as
# EXPECTED_CAN, because they answer from the post and the user only. A
# visitor is user 0. __return_true would answer true in every row.
EXPECTED_FILTERS = {
    "wordpresshx_admin": answers(True, True, True),
    "wordpresshx_editor": answers(True, True, False),
    "wordpresshx_writer": answers(False, False, False),
    "wordpresshx_other": answers(False, False, False),
    "wordpresshx_subscriber": answers(False, False, False),
    "visitor": answers(False, False, False),
}


def run(arguments: list[str], **options) -> subprocess.CompletedProcess[str]:
    return subprocess.run(arguments, text=True, capture_output=True, check=True, **options)


def require(condition: bool, message: str) -> None:
    if not condition:
        raise SystemExit(message)


def build_plugin(runtime_root: Path, parent: Path) -> Path:
    cli = ["node", str(runtime_root.resolve() / "index.js")]
    run([*cli, "new", "plugin", SLUG, "--project", str(parent), "--json"])
    project = parent / SLUG
    source_root = project / "src/task/board"
    (source_root / "Site.hx").write_text(SITE_SOURCE, encoding="utf-8")
    (source_root / "Task.hx").write_text(TASK_SOURCE, encoding="utf-8")
    (source_root / "Tasks.hx").write_text(TASKS_SOURCE, encoding="utf-8")
    result = subprocess.run([*cli, "build", "--project", str(project), "--json"], text=True, capture_output=True, check=False)
    require(result.returncode == 0, f"wphx build failed ({result.returncode}):\n{result.stdout}\n{result.stderr}")
    events = [json.loads(line) for line in result.stdout.splitlines()]
    quality = next(event for event in events if event.get("stage") == "format-and-static-check" and event.get("event") == "stage-completed")
    require(quality["status"] == "passed", f"generated PHP quality gate did not pass: {quality!r}")
    plugin = project / "build/wordpress" / SLUG
    # The generated PHP itself is checked by its reviewed copy and against
    # stand-ins in test-project-api.py; this lane checks what WordPress does with it.
    reject_tampered_plans(cli, project)
    return plugin


def rest(base_url: str, method: str, path: str, user: dict[str, object] | None, body: object = None) -> tuple[int, object]:
    url = base_url + "/?rest_route=" + urllib.parse.quote(path, safe="/")
    headers = {"Accept": "application/json"}
    data = None
    if body is not None:
        data = json.dumps(body).encode()
        headers["Content-Type"] = "application/json"
    if user is not None:
        token = base64.b64encode(f"{user['login']}:{user['password']}".encode()).decode()
        headers["Authorization"] = "Basic " + token
    request = urllib.request.Request(url, data=data, headers=headers, method=method)
    try:
        with urllib.request.urlopen(request, timeout=30) as response:
            return response.status, json.loads(response.read())
    except urllib.error.HTTPError as error:
        return error.code, json.loads(error.read())


def refusal(answer: tuple[int, object]) -> tuple[int, dict[str, object]]:
    status, body = answer
    require(isinstance(body, dict), f"a refusal is not an object: {body!r}")
    return status, {"code": body.get("code"), "message": body.get("message")}


def page(port: int, path: str) -> tuple[int, str]:
    connection = http.client.HTTPConnection("127.0.0.1", port, timeout=30)
    connection.request("GET", path, headers={"Host": "wordpresshx.test"})
    response = connection.getresponse()
    content = response.read().decode("utf-8")
    connection.close()
    return response.status, content


def exercise(site, plugin: Path, scratch: Path) -> dict[str, object]:
    install = site.php("/opt/wordpresshx/install.php")
    require(install == {"freshInstall": True, "installed": True, "seed": "sdk-090"}, f"unexpected install: {install!r}")
    site.copy(plugin, f"/var/www/html/wp-content/plugins/{SLUG}")
    site.copy(ROOT / "compiler/wordpress/runtime/activate-plugin.php", "/opt/wordpresshx/activate-plugin.php")
    site.copy(ROOT / "scripts/scaffold/plugin-content-wordpress.php", PROBE)
    mu_plugin = scratch / "wordpresshx-content-lane.php"
    mu_plugin.write_text(APPLICATION_PASSWORDS_MU_PLUGIN, encoding="utf-8")
    run([*site.compose, "exec", "--no-TTY", "wordpress-mysql", "mkdir", "-p", "/var/www/html/wp-content/mu-plugins"])
    site.copy(mu_plugin, "/var/www/html/wp-content/mu-plugins/wordpresshx-content-lane.php")
    users = site.php(PROBE, "prepare")
    require(
        {name: user["roles"] for name, user in users.items()}
        == {
            "administrator": ["administrator"],
            "editor": ["editor"],
            "writer": ["contributor"],
            "other": ["contributor"],
            "subscriber": ["subscriber"],
        },
        f"unexpected users: {users!r}",
    )
    before = site.php(PROBE, "rules")
    require(before == {"permalinkStructure": "/%postname%/", "stored": True, "task": []}, f"unexpected rules before activation: {before!r}")
    activation = site.php("/opt/wordpresshx/activate-plugin.php", PLUGIN, BOOTSTRAP)
    require(
        activation.get("active") is True and activation.get("booted") is True and activation.get("error") is None
        and activation.get("outputBytes") == 0,
        f"plugin did not activate cleanly: {activation!r}",
    )
    registered = site.php(PROBE, "registered", BRIDGE)
    require(registered == EXPECTED_REGISTERED, "unexpected registration:\n" + json.dumps(registered, indent=2))
    # The activation flush wrote the post type's URLs into the stored rules.
    rules = site.php(PROBE, "rules")
    for pattern, query in EXPECTED_RULES.items():
        require(rules["task"].get(pattern) == query, f"the stored rules lack {pattern} => {query}: {rules!r}")

    base_url = f"http://127.0.0.1:{site.port()}"
    status, post_type = rest(base_url, "GET", f"/wp/v2/types/{POST_TYPE}", None)
    require(
        status == 200 and (post_type["slug"], post_type["rest_base"], post_type["name"]) == (POST_TYPE, POST_TYPE, "Tasks"),
        f"the REST API does not describe the post type: {status} {post_type!r}",
    )
    status, schema = rest(base_url, "OPTIONS", f"/wp/v2/{POST_TYPE}", None)
    properties = schema["schema"]["properties"]["meta"]["properties"] if status == 200 else {}
    shown = {
        key: {name: value for name, value in properties.get(key, {}).items() if name in {"type", "title", "default", "minimum", "maximum"}}
        for key in EXPECTED_SCHEMA
    }
    require(shown == EXPECTED_SCHEMA, f"the REST schema of the meta differs: {json.dumps(properties, indent=2)}")

    collection = f"/wp/v2/{POST_TYPE}"
    # A contributor creates a draft with two meta values; the Haxe method trims
    # the due date, and estimate reads its default.
    status, created = rest(
        base_url, "POST", collection, users["writer"], {"title": "Write the report", "status": "draft", "meta": {"_task_board_due": "  2026-12-31 ", "_task_board_done": True}}
    )
    require(status == 201 and created["meta"] == meta("2026-12-31", True, 1), f"create answered {status}: {created!r}")
    task = f"{collection}/{created['id']}"
    observed: dict[str, object] = {"created": status}
    # A value needs edit_post on the post and, for estimate, manage_options.
    cases = [
        ("writerEstimate", users["writer"], {"_task_board_estimate": 3}, (403, CANNOT_UPDATE_ESTIMATE)),
        ("otherWriter", users["other"], {"_task_board_done": False}, (403, CANNOT_EDIT_POST)),
        ("subscriber", users["subscriber"], {"_task_board_done": False}, (403, CANNOT_EDIT_POST)),
        ("visitor", None, {"_task_board_done": False}, (401, CANNOT_EDIT_POST)),
        ("editorEstimate", users["editor"], {"_task_board_estimate": 3}, (403, CANNOT_UPDATE_ESTIMATE)),
        # null deletes, and deleting asks the same auth callback (delete_post_meta).
        ("editorEstimateDelete", users["editor"], {"_task_board_estimate": None}, (403, CANNOT_DELETE_ESTIMATE)),
        # The task has no stored estimate, so even the value the editor reads,
        # the default, is a write that needs the capability: WordPress skips the
        # check only for a value equal to a stored row.
        ("editorEstimateDefault", users["editor"], {"_task_board_estimate": 1}, (403, CANNOT_UPDATE_ESTIMATE)),
        (
            "adminNotInt",
            users["administrator"],
            {"_task_board_estimate": "many"},
            (400, {"code": "rest_invalid_type", "message": "meta._task_board_estimate is not of type integer."}),
        ),
        (
            "adminWide",
            users["administrator"],
            {"_task_board_estimate": 3000000000},
            (
                400,
                {
                    "code": "rest_out_of_bounds",
                    "message": "meta._task_board_estimate must be between -2147483648 (inclusive) and 2147483647 (inclusive)",
                },
            ),
        ),
    ]
    for name, user, values, expected in cases:
        answer = refusal(rest(base_url, "POST", task, user, {"meta": values}))
        require(answer == expected, f"{name}: expected {expected!r}, got {answer!r}")
        observed[name] = answer[0]
    # Nothing that was refused changed the stored values.
    status, read = rest(base_url, "GET", task, users["administrator"])
    require(status == 200 and read["meta"] == meta("2026-12-31", True, 1), f"a refused write changed the task: {read!r}")
    status, edited = rest(base_url, "POST", task, users["editor"], {"meta": {"_task_board_done": False, "_task_board_due": "2027-01-02"}})
    require(status == 200 and edited["meta"] == meta("2027-01-02", False, 1), f"the editor's write answered {status}: {edited!r}")
    status, estimated = rest(base_url, "POST", task, users["administrator"], {"meta": {"_task_board_estimate": 5}})
    require(status == 200 and estimated["meta"]["_task_board_estimate"] == 5, f"the administrator's write answered {status}: {estimated!r}")
    # null deletes the row: the default reads again. WordPress first checks the
    # stored value against the schema, which accepts the stored false, '0'.
    status, reset = rest(base_url, "POST", task, users["administrator"], {"meta": {"_task_board_estimate": None, "_task_board_done": None}})
    require(status == 200 and reset["meta"] == meta("2027-01-02", False, 1), f"the reset answered {status}: {reset!r}")
    # A Bool stored as true reads its default, false, once the reset deleted its row.
    status, done = rest(base_url, "POST", task, users["administrator"], {"meta": {"_task_board_done": True}})
    require(status == 200 and done["meta"]["_task_board_done"] is True, f"marking the task done answered {status}: {done!r}")
    status, reset = rest(base_url, "POST", task, users["administrator"], {"meta": {"_task_board_done": None}, "status": "publish"})
    require(status == 200 and reset["meta"] == meta("2027-01-02", False, 1), f"the reset of done answered {status}: {reset!r}")
    # The published task and its meta are public, as the meta's REST exposure says.
    status, public = rest(base_url, "GET", task, None)
    require(status == 200 and public["meta"] == meta("2027-01-02", False, 1), f"the public task answered {status}: {public!r}")
    observed.update({"editor": 200, "administrator": 200, "reset": 200, "public": 200})

    status, html = page(site.port(), "/task/write-the-report/")
    require(status == 200 and "Write the report" in html, f"the task's URL answered {status}")
    status, html = page(site.port(), "/task/")
    require(status == 200 and "Write the report" in html, f"the archive answered {status}")

    direct = site.php(PROBE, "direct", str(created["id"]), BRIDGE)
    require(direct["writes"] == EXPECTED_WRITES, "unexpected direct writes:\n" + json.dumps(direct["writes"], indent=2))
    require(direct["can"] == EXPECTED_CAN, "unexpected meta capabilities:\n" + json.dumps(direct["can"], indent=2))
    # The auth callbacks themselves, asked as map_meta_cap asks them: their own
    # answer, whatever WordPress allowed so far.
    require(direct["filters"] == EXPECTED_FILTERS, "unexpected auth callback answers:\n" + json.dumps(direct["filters"], indent=2))

    deactivated = site.php(PROBE, "deactivate", PLUGIN)
    require(deactivated == {"active": False, "postTypeExists": False, "taskRules": []}, f"unexpected deactivation: {deactivated!r}")
    status, _html = page(site.port(), "/task/write-the-report/")
    require(status == 404, f"the task's URL answered {status} after deactivation")
    return {
        "wordpress": registered["wordpressVersion"],
        "postType": POST_TYPE,
        "rest": observed,
        "directWrites": len(EXPECTED_WRITES),
        "rejectedTamperedPlans": len(PLAN_TAMPERING),
        "deactivated": "type-and-urls-gone",
    }


def main() -> None:
    if len(sys.argv) != 2:
        raise SystemExit("usage: test-plugin-content.py <compiled-wphx-runtime>")
    shared_runtime = Path(sys.argv[1])
    with tempfile.TemporaryDirectory(prefix="wordpresshx-content-types-") as raw:
        runtime_root = plugin_blocks.private_runtime(shared_runtime, Path(raw))
        projects = Path(raw) / "projects"
        projects.mkdir()
        plugin = build_plugin(runtime_root, projects)
        with settings_lane.WordPressSite(f"wordpresshx-content-{Path(raw).name[-8:].lower()}") as site:
            result = exercise(site, plugin, Path(raw))
    print(json.dumps(result, sort_keys=True))


if __name__ == "__main__":
    main()
