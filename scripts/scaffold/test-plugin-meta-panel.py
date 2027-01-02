#!/usr/bin/env python3
"""Build a plugin with block editor panels for its typed post meta, and use them in WordPress 7.0.

The project packages/cli/test/plugin-meta-panel declares, in `task.panel.Site`,
three post types: tasks, whose class has a due date (String), a done flag (Bool)
and an estimate (Int) that needs manage_options; reviews, whose
score and votes (Int) need it too; and chores, with a room (String), an effort (Int)
that needs manage_options, an urgent flag and an archived flag (Bool), and a
day and a backup day (the closed set Day); two blocks, one static and one
dynamic, with an attribute of the same set; and an
`Editor.metaPanel` for each. The chore panel has `controls`: the room, the
effort and the backup day in the plugin's own components
(editor/ChoreControls.hx), and `archived` hidden. One `wphx build` must compile them, and the test checks,
with expected values written by hand:

- that the shared CLI runtime, which has no browser SDK, builds the same task
  type without a panel (packages/cli/test/plugin-meta-panel/without-panel),
  as server code only, and refuses the panel plugin with WPHX3500, as its
  panels are browser code;

- the plugin's editor extensions script and its dependencies, among them
  core-data's useEntityProp (wp-core-data), against the golden in
  packages/cli/test/plugin-meta-panel/expected;
- in a fresh WordPress 7.0 site, that the plugin filters the block editor's
  settings and its post types' REST updates, and what the settings filter
  tells each user about each post: an administrator may write every field,
  an editor every field but the estimate and the score; the site editor,
  which opens no post, and a core post get nothing, other settings survive,
  and arguments that WordPress does not pass come back unchanged;
- in the same site, that core's REST API refuses a word that the closed set does
  not have, and that a word left in the database, also one in other letter case
  or with a space, reads as the default in the plugin's own code, is listed
  under the default, and is replaced by a write;
- in the same site, that WordPress knows the set's words as the `enum` of the
  blocks' attributes, and that a stored day that is none of them shows the
  default, also when the render callback is called without WordPress's check;
- in the editor, with SCRIPT_DEBUG on and no console error or warning,
  everything plugin-meta-panel-playwright.mjs describes: each user's panel
  starts closed, the default Review title is translated for a German user, each control
  shows the post's value or the field's default, edits are undo levels that
  Undo and Redo step through, a number that is no whole number in range is
  not written, text typed over a value gives way when Undo changes it,
  settings about another post or with values of another type hide the
  fields, the saved values reload, each panel shows only in its own post
  type's editor, a task whose estimate row holds a value outside the Int
  range (written past the sanitize callback, as a key adopted with @:key may
  hold) saves a change of its due date and keeps the row, then replaces it
  when the estimate is set, a meta edit of one key leaves every key in the
  post's edits, an editor sees no estimate and saves without one, and gets
  no review panel at all; with Custom Fields enabled, the classic box sends
  the previous vote count after the REST edit of both review fields, and
  the score on its default key survives; in the chore panel, the hidden field has no
  control, and an archived chore stays archived through a save; the plugin's
  own controls show, edit and save the room and the effort as undo levels,
  the room's control keeps state of its own (a hook) while the panel renders
  again, the effort's control cannot write one hour more than 2147483647,
  and an editor sees no effort control; the panel's list offers the days with
  their labels, the plugin's own control reads and sets the backup day, and a
  chore whose day row holds an unknown word shows the default and keeps the
  row through a save of another field; both blocks' lists offer the same
  days, a choice shows in the editor, after a reload and on the public page,
  and stored blocks with an unknown day are valid and show the default; and
  axe finds no fault in the panels, whose controls the Tab key reaches in
  order, each with a focus that a person can see.
  accessibility-pages-playwright.mjs first tries that check on pages written
  by hand, without WordPress;
- what WordPress stored after the editor run: through get_post_meta, the
  stored rows and the REST API; and that each save answered 200 and sent
  every meta value of the task that the REST API read;
- no request of the editor run called _doing_it_wrong().

usage: test-plugin-meta-panel.py <compiled-runtime-root>
"""

from __future__ import annotations

import hashlib
import json
import re
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path

SCRIPT_DIRECTORY = Path(__file__).resolve().parent
sys.path.insert(0, str(SCRIPT_DIRECTORY))

from importlib import import_module  # noqa: E402

plugin_production = import_module("test-plugin-production")
blocks_lane = import_module("test-plugin-blocks")
inner_blocks = import_module("test-plugin-inner-blocks")
Runtime = plugin_production.Runtime
Site = inner_blocks.Site
require = inner_blocks.require

ROOT = SCRIPT_DIRECTORY.parents[1]
FIXTURE = ROOT / "packages/cli/test/plugin-meta-panel"
NODE_MODULES = ROOT / "packages/gutenberg/build-tooling/node_modules"
PLAYWRIGHT_IMAGE = inner_blocks.PLAYWRIGHT_IMAGE
SERVICE = inner_blocks.SERVICE
SLUG = "task-panel"
HELPER = "/opt/wordpresshx/plugin-meta-panel-wordpress.php"
DUE, DONE, ESTIMATE = "_task_panel_due", "_task_panel_done", "_task_panel_estimate"
SCORE, VOTES = "_task_panel_score", "review_votes"
ROOM, EFFORT, URGENT, ARCHIVED = "_task_panel_room", "_task_panel_effort", "_task_panel_urgent", "_task_panel_archived"
DAY, BACKUP = "_task_panel_day", "_task_panel_backup"
TASK_KEYS = sorted([DUE, DONE, ESTIMATE])
CHORE_KEYS = sorted([ROOM, EFFORT, URGENT, ARCHIVED, DAY, BACKUP])
# The plugin's sources below src/task/panel: the entry point, the post type classes, the chore panel's controls, and the
# two blocks with their views.
SOURCES = ("Site.hx", "Task.hx", "Review.hx", "Chore.hx", "Chores.hx", "Day.hx", "DayNote.hx", "DayBadge.hx", "editor/ChoreControls.hx", "editor/DayViews.hx",
           "markup/DayBadgeView.hx")  # fmt: skip
# The dependency file that @wordpress/scripts writes for the extensions script, which WordPress reads to enqueue it.
EXTENSIONS_ASSET = re.compile(r"<\?php return array\('dependencies' => array\((?P<deps>'[a-z0-9-]+'(?:, '[a-z0-9-]+')*)\), 'version' => '[0-9a-f]{20}'\);\n")


def copy_sources(package: Path) -> None:
    for name in SOURCES:
        (package / name).parent.mkdir(exist_ok=True)
        shutil.copyfile(FIXTURE / name, package / name)


def build(runtime: Runtime, evidence: Path) -> Path:
    parent = evidence / "panel"
    parent.mkdir()
    runtime.scaffold(["new", "plugin", SLUG, "--project", str(parent)])
    project = parent / SLUG
    package = project / "src/task/panel"
    copy_sources(package)
    documents = runtime.command(project, "build")
    require(any(value.get("event") == "build-published" for value in documents), "the build published nothing")
    plugin = project / "build/wordpress" / SLUG
    files = {path.relative_to(plugin).as_posix() for path in plugin.rglob("*") if path.is_file()}
    # The panels are editor entries, in the extensions script; the blocks have a script of their own.
    require({"editor/extensions.js", "editor/extensions.asset.php", "editor/editor.js"} <= files, f"unexpected editor files: {sorted(files)}")
    plugin_production.assert_public_plugin_permissions(plugin)
    expected_asset = json.loads((FIXTURE / "expected/extensions-asset.json").read_text())
    asset = (plugin / "editor/extensions.asset.php").read_text(encoding="utf-8")
    match = EXTENSIONS_ASSET.fullmatch(asset)
    require(match is not None, f"editor/extensions.asset.php is not the @wordpress/scripts dependency file: {asset!r}")
    dependencies = [value[1:-1] for value in match.group("deps").split(", ")]
    require(dependencies == expected_asset["dependencies"], f"the editor extensions script depends on {dependencies}")
    return plugin


def without_sdk(shared_runtime: Path, evidence: Path) -> dict[str, object]:
    """The shared runtime has no browser SDK. A plugin whose post types have no meta panel builds with it, as an
    install without the SDK builds such a plugin; with a meta panel, an editor entry in browser code, it stops."""
    require(not (shared_runtime / "browser-sdk").exists(), "the shared CLI runtime exposes the browser SDK")
    runtime = Runtime(shared_runtime, plugin_production.exact_environment())
    parent = evidence / "without-sdk"
    parent.mkdir()
    runtime.scaffold(["new", "plugin", "task-plain", "--project", str(parent)])
    plain = parent / "task-plain"
    for name in ("Site.hx", "Task.hx"):
        shutil.copyfile(FIXTURE / "without-panel" / name, plain / "src/task/plain" / name)
    documents = runtime.command(plain, "build")
    require(any(value.get("event") == "build-published" for value in documents), "the plugin without a panel did not build without the SDK")
    require(not (plain / "build/wordpress/task-plain/editor").exists(), "the plugin without a panel has an editor script")
    # The same plugin with a panel, and no block: the server markup of a block would need the SDK before the panel does.
    site = plain / "src/task/plain/Site.hx"
    source = site.read_text(encoding="utf-8")
    site.write_text(source.replace("\t\tpostTypes: [", '\t\teditor: [Editor.metaPanel(Task, {title: "Task details"})],\n\t\tpostTypes: ['), encoding="utf-8")
    refused = runtime.command(plain, "build", expected=6)
    codes = [value["payload"]["diagnostic"]["code"] for value in refused if value.get("event") == "diagnostic"]
    require(codes == ["WPHX3500"], f"the plugin with a panel reported {codes} without the SDK")
    return {"withoutPanel": "built", "withPanel": codes[0]}


def playwright(tooling: Path, script: Path, network: str, *arguments: str) -> None:
    """Runs the script, which loads accessibility.mjs, in the Playwright image, with `tooling` as its directory."""
    tooling.mkdir()
    for source in (script, ROOT / "scripts/testing/accessibility.mjs"):
        shutil.copyfile(source, tooling / source.name)
    result = subprocess.run(
        [
            "docker", "run", "--rm", "--network", network, "--ipc=host",
            # node_modules sits beside the script's directory, so Docker makes no mount point in it.
            "--mount", f"type=bind,src={tooling},dst=/work/tooling",
            "--mount", f"type=bind,src={NODE_MODULES},dst=/work/node_modules,readonly",
            "-w", "/work/tooling", PLAYWRIGHT_IMAGE,
            "node", script.name, *arguments,
        ],
        stdout=sys.stderr,
        stderr=sys.stderr,
        check=False,
    )  # fmt: skip
    require(result.returncode == 0, f"{script.name} exited {result.returncode} (137 means the container was killed)")


def run_editor(site: Site, scratch: Path, adopted: int, largest: int, stored_days: int) -> dict[str, object]:
    tooling = scratch / "tooling"
    script = SCRIPT_DIRECTORY / "plugin-meta-panel-playwright.mjs"
    playwright(tooling, script, f"{site.project}_default", f"http://{SERVICE}", "/work/tooling/evidence.json", str(adopted), str(largest), str(stored_days))
    evidence = json.loads((tooling / "evidence.json").read_text())
    require(evidence.get("outcome") == "passed", f"the editor check failed: {evidence!r}")
    return evidence


def value(rows: list[str] | None, reads: object, rest: object) -> dict[str, object]:
    return {"rows": rows, "reads": reads, "rest": rest}


def wordpress(plugin: Path, scratch: Path) -> dict[str, object]:
    site = Site()
    try:
        site.start()
        install_result = site.php("/opt/wordpresshx/install.php")
        require(install_result == {"freshInstall": True, "installed": True, "seed": "sdk-090"}, f"unexpected install: {install_result!r}")
        for helper in ("plugin-blocks-wordpress.php", "plugin-inner-blocks-wordpress.php", "plugin-meta-panel-wordpress.php"):
            site.copy(SCRIPT_DIRECTORY / helper, f"/opt/wordpresshx/{helper}")
        # One must-use plugin records every _doing_it_wrong() call of the browser's requests; the other turns off the
        # block directory, whose inserter would search WordPress.org.
        site.run("exec", "--no-TTY", SERVICE, "mkdir", "-p", "/var/www/html/wp-content/mu-plugins")
        for mu_plugin in ("widgets-probe-mu-plugin.php", "no-block-directory-mu-plugin.php"):
            site.copy(SCRIPT_DIRECTORY / mu_plugin, f"/var/www/html/wp-content/mu-plugins/{mu_plugin}")
        site.copy(plugin, f"/var/www/html/wp-content/plugins/{SLUG}")
        activation = site.php("/opt/wordpresshx/plugin-blocks-wordpress.php", "activate", SLUG, f"{SLUG}/day-badge")
        require(activation == {"activationOutputBytes": 0, "pluginActive": True}, f"the plugin did not activate cleanly: {activation!r}")
        users = site.php(HELPER, "prepare")
        require(
            users
            == {
                "wordpresshx_admin": {"roles": ["administrator"], "manageOptions": True, "locale": "en_US"},
                "wordpresshx_editor": {"roles": ["editor"], "manageOptions": False, "locale": "en_US"},
                "wordpresshx_translator": {"roles": ["administrator"], "manageOptions": True, "locale": "de_DE"},
            },
            f"unexpected users: {users!r}",
        )
        # WordPress names each plugin language pack after the script path. Only the extensions script gets this translation.
        catalog = scratch / f"{SLUG}-de_DE-{hashlib.md5(b'editor/extensions.js').hexdigest()}.json"
        messages = {"": {"domain": "messages", "lang": "de_DE"}, "Review": ["Rezension"]}
        catalog.write_text(json.dumps({"domain": "messages", "locale_data": {"messages": messages}}), encoding="utf-8")
        languages = "/var/www/html/wp-content/languages/plugins"
        site.run("exec", "--no-TTY", SERVICE, "mkdir", "-p", languages)
        site.copy(catalog, f"{languages}/{catalog.name}")
        # A task whose estimate row holds a value outside the Int range, written past the plugin's sanitize callback.
        adopted = site.php(HELPER, "adopt")
        require(adopted["rows"] == ["3000000000"], f"unexpected adopted task: {adopted!r}")
        # A chore whose effort is the largest Int, so that one hour more is outside the range, and which is archived.
        largest = site.php(HELPER, "chore")
        require(largest["rows"] == ["2147483647"] and largest["archived"] == ["1"], f"unexpected chore: {largest!r}")
        # A closed set: core's REST API takes only its words (rest_validate_enum: 'rest_not_in_enum') and shows null for a
        # stored word that is none of them (WP_REST_Meta_Fields::prepare_value). The plugin's own code reads such a word as
        # the default, as it reads a post without a row, so the filter by the default lists them all.
        days = site.php(HELPER, "days")
        refused = [400, "rest_not_in_enum"]
        require(
            days
            == {
                "core": {"unset": "any", "weekend": "weekend", "case": None, "space": None, "gone": None, "empty": None, "array": None},
                "refused": {"sunday": refused, "Weekend": refused, "weekend ": refused, "": refused},
                "plan": {
                    "any": [200, [f"{title} on any day" for title in ("array", "case", "empty", "gone", "space", "unset")]],
                    "workday": [200, []],
                    "weekend": [200, ["weekend at the weekend"]],
                },
                "written": [200, ["gone now on a workday"]],
                "stored": ["workday"],
            },
            "unexpected days of chores:\n" + json.dumps(days, indent=2),
        )
        # The same set as a block attribute. WordPress replaces a stored day that its `enum` does not have by the default
        # (WP_Block_Type::prepare_attributes_for_render), and so does the plugin when its callback is called directly. The
        # note's HTML is the post's own.
        blocks = site.php(HELPER, "day-blocks")
        attribute = {"type": "string", "enum": ["any", "workday", "weekend"]}
        weekend, workday = "Open at the weekend", "Open on workdays"
        require(
            {key: found for key, found in blocks.items() if key != "post"}
            == {
                "note": attribute | {"default": "any"},
                "badge": attribute | {"default": "workday"},
                "shown": ["Whenever", weekend, workday, workday, workday],
                "direct": [weekend, workday, workday, workday, workday],
            },
            "unexpected days of blocks:\n" + json.dumps(blocks, indent=2),
        )
        registered = site.php(HELPER, "registered")
        require(
            registered
            == {"editorSettings": 10, "restUnchanged": {"task_panel_task": 10, "task_panel_review": 10, "task_panel_chore": 10}},
            f"unexpected filters: {registered!r}",
        )

        on = site.php("/opt/wordpresshx/plugin-inner-blocks-wordpress.php", "script-debug", "on")
        require(on == {"scriptDebug": True}, f"unexpected SCRIPT_DEBUG change: {on!r}")
        try:
            editor = run_editor(site, scratch, adopted["post"], largest["post"], blocks["post"])
        finally:
            site.php("/opt/wordpresshx/plugin-inner-blocks-wordpress.php", "script-debug", "off")
        task, editor_task = editor["task"], editor["editorTask"]
        review, editor_review = editor["adminReview"], editor["editorReview"]
        chore = editor["chore"]
        translated = editor["customFields"]["post"]

        # The administrator's task, twice (the second after an edit and its undo), the administrator's adopted task,
        # twice, the administrator's two chores, the editor's task and two saves of the translator's review.
        # Each REST save answered 200 and sent every
        # meta value of the post that the REST API read: the administrator's edits, also the hidden archived flag of a
        # chore, and the editor's changed due date with the done flag and the estimate it read, the default 1 of a
        # task without a stored estimate. The adopted task's estimate, which the REST API reads as null, is not sent
        # with the due date, and is sent once it is set; nor is the day of the archived chore, whose row holds an
        # unknown word.
        require(
            editor["saves"]
            == [
                {"user": "wordpresshx_admin", "postType": "task_panel_task", "post": task, "status": 200, "metaKeys": TASK_KEYS},
                {"user": "wordpresshx_admin", "postType": "task_panel_task", "post": task, "status": 200, "metaKeys": TASK_KEYS},
                {"user": "wordpresshx_admin", "postType": "task_panel_task", "post": adopted["post"], "status": 200, "metaKeys": [DONE, DUE]},
                {"user": "wordpresshx_admin", "postType": "task_panel_task", "post": adopted["post"], "status": 200, "metaKeys": TASK_KEYS},
                {"user": "wordpresshx_admin", "postType": "task_panel_chore", "post": chore, "status": 200, "metaKeys": CHORE_KEYS},
                {"user": "wordpresshx_admin", "postType": "task_panel_chore", "post": largest["post"], "status": 200, "metaKeys": [key for key in CHORE_KEYS if key != DAY]},
                {"user": "wordpresshx_editor", "postType": "task_panel_task", "post": editor_task, "status": 200, "metaKeys": TASK_KEYS},
                {"user": "wordpresshx_translator", "postType": "task_panel_review", "post": translated, "status": 200, "metaKeys": [SCORE, VOTES]},
                {"user": "wordpresshx_translator", "postType": "task_panel_review", "post": translated, "status": 200, "metaKeys": [SCORE, VOTES]},
            ],
            f"unexpected saves: {editor['saves']!r}",
        )
        # What WordPress stored. The administrator's save wrote all three values; the editor's wrote the due date and
        # the done flag (false, stored as '0'), and left out the estimate: the plugin's REST filter drops a value
        # that the user may not write and that equals the default of a post without a row.
        stored = {
            "task": site.php(HELPER, "read", str(task)),
            "editorTask": site.php(HELPER, "read", str(editor_task)),
            "review": site.php(HELPER, "read", str(translated)),
            "adopted": site.php(HELPER, "read", str(adopted["post"])),
            "chore": site.php(HELPER, "read", str(chore)),
            "largest": site.php(HELPER, "read", str(largest["post"])),
        }
        require(
            stored
            == {
                "task": {
                    "status": 200,
                    "author": "wordpresshx_admin",
                    "meta": {
                        DUE: value(["2026-12-31"], "2026-12-31", "2026-12-31"),
                        DONE: value(["1"], "1", True),
                        ESTIMATE: value(["5"], "5", 5),
                    },
                },
                "editorTask": {
                    "status": 200,
                    "author": "wordpresshx_editor",
                    "meta": {
                        DUE: value(["2027-01-15"], "2027-01-15", "2027-01-15"),
                        DONE: value(["0"], "0", False),
                        ESTIMATE: value(None, 1, 1),
                    },
                },
                # The REST response showed 8 and 9. The Custom Fields form then rewrote only the adopted key.
                "review": {
                    "status": 200,
                    "author": "wordpresshx_translator",
                    "meta": {
                        SCORE: value(["8"], "8", 8),
                        VOTES: value(["3"], "3", 3),
                    },
                },
                # The due date changed, the done flag stored its default, and the estimate, kept by the first save
                # (the browser check reads it as null after it), is the value set in the panel.
                "adopted": {
                    "status": 200,
                    "author": "wordpresshx_admin",
                    "meta": {
                        DUE: value(["2027-03-01"], "2027-03-01", "2027-03-01"),
                        DONE: value(["0"], "0", False),
                        ESTIMATE: value(["7"], "7", 7),
                    },
                },
                # The plugin's own controls wrote the room and the effort; the panel's toggle wrote the urgent flag; the
                # hidden archived flag has no control, and the save stored its default, which the editor sent.
                "chore": {
                    "status": 200,
                    "author": "wordpresshx_admin",
                    "meta": {
                        ROOM: value(["Kitchen"], "Kitchen", "Kitchen"),
                        EFFORT: value(["3"], "3", 3),
                        URGENT: value(["1"], "1", True),
                        ARCHIVED: value(["0"], "0", False),
                        DAY: value(["weekend"], "weekend", "weekend"),
                        BACKUP: value(["workday"], "workday", "workday"),
                    },
                },
                # One hour more than 2147483647 wrote nothing; one hour less then wrote 2147483646. The save also
                # stored the untouched defaults that it sent, as the CLI README's limits say, and kept the hidden
                # field's stored true: the panel has no control of it, and sent the value it loaded.
                "largest": {
                    "status": 200,
                    "author": "wordpresshx_admin",
                    "meta": {
                        ROOM: value([""], "", ""),
                        EFFORT: value(["2147483646"], "2147483646", 2147483646),
                        URGENT: value(["0"], "0", False),
                        ARCHIVED: value(["1"], "1", True),
                        DAY: value(["sunday"], "sunday", None),
                        BACKUP: value(["any"], "any", "any"),
                    },
                },
            },
            "unexpected stored meta:\n" + json.dumps(stored, indent=2),
        )
        # What the settings filter tells each user about each post: the keys that edit_post_meta allows.
        settings = {
            "adminTask": site.php(HELPER, "settings", "wordpresshx_admin", str(task)),
            "editorTask": site.php(HELPER, "settings", "wordpresshx_editor", str(task)),
            "adminReview": site.php(HELPER, "settings", "wordpresshx_admin", str(review)),
            "editorReview": site.php(HELPER, "settings", "wordpresshx_editor", str(editor_review)),
            "adminChore": site.php(HELPER, "settings", "wordpresshx_admin", str(chore)),
            "editorChore": site.php(HELPER, "settings", "wordpresshx_editor", str(chore)),
            "siteEditor": site.php(HELPER, "settings", "wordpresshx_admin", "0"),
            # WordPress's sample post, a core post, whose type has no panel.
            "corePost": site.php(HELPER, "settings", "wordpresshx_admin", "1"),
        }
        require(
            settings
            == {
                "adminTask": {"panel": {"postId": task, "writable": [DUE, DONE, ESTIMATE]}, "otherKept": True},
                "editorTask": {"panel": {"postId": task, "writable": [DUE, DONE]}, "otherKept": True},
                "adminReview": {"panel": {"postId": review, "writable": [SCORE, VOTES]}, "otherKept": True},
                "editorReview": {"panel": {"postId": editor_review, "writable": []}, "otherKept": True},
                # The hidden field is writable too: `Hidden` leaves out its control, not the capability.
                "adminChore": {"panel": {"postId": chore, "writable": [ROOM, EFFORT, URGENT, ARCHIVED, DAY, BACKUP]}, "otherKept": True},
                "editorChore": {"panel": {"postId": chore, "writable": [ROOM, URGENT, ARCHIVED, DAY, BACKUP]}, "otherKept": True},
                "siteEditor": {"panel": None, "otherKept": True},
                "corePost": {"panel": None, "otherKept": True},
            },
            "unexpected editor settings:\n" + json.dumps(settings, indent=2),
        )
        edges = site.php(HELPER, "edges")
        require(
            edges == {"notArray": "settings", "notContext": {"kept": True}, "noContext": {"kept": True}},
            f"the settings filter changed arguments that WordPress does not pass: {edges!r}",
        )
        doing_it_wrong = site.php("/opt/wordpresshx/plugin-blocks-wordpress.php", "doing-it-wrong", SLUG, f"{SLUG}/day-badge")
        require(doing_it_wrong == [], f"WordPress reported _doing_it_wrong() during the editor run: {doing_it_wrong!r}")
    finally:
        site.down()
    return {"editor": editor, "stored": stored, "settings": len(settings)}


def run(shared_runtime: Path) -> dict[str, object]:
    started = time.monotonic()
    with tempfile.TemporaryDirectory(prefix="wordpresshx-meta-panel-") as raw:
        evidence = Path(raw).resolve()
        # First, that the focus check, on which the editor run relies, tells a visible focus from an invisible one.
        playwright(evidence / "focus-pages", ROOT / "scripts/testing/accessibility-pages-playwright.mjs", "none")
        pages_seconds = round(time.monotonic() - started)
        sdk = without_sdk(shared_runtime, evidence)
        runtime = Runtime(blocks_lane.private_runtime(shared_runtime, evidence), plugin_production.exact_environment())
        plugin = build(runtime, evidence)
        built_seconds = round(time.monotonic() - started) - pages_seconds
        site = wordpress(plugin, evidence)
    return {
        "check": "wordpresshx-plugin-meta-panel-v1",
        "withoutSdk": sdk,
        "wordpress": site,
        "seconds": {"focusPages": pages_seconds, "build": built_seconds, "total": round(time.monotonic() - started)},
        "outcome": "passed",
    }


def main() -> None:
    if len(sys.argv) != 2:
        raise SystemExit("usage: test-plugin-meta-panel.py <compiled-runtime-root>")
    print(json.dumps(run(Path(sys.argv[1])), sort_keys=True, separators=(",", ":")))


if __name__ == "__main__":
    main()
