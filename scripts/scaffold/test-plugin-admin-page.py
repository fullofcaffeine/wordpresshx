#!/usr/bin/env python3
"""A Haxe-only admin page, built by wphx and used in real WordPress 7.0.

The plugin declares Tools > Task review with AdminPage.of: a loader that
lists the plugin's posts, a body of server HXX with a table and a form in
each row, a button that needs a capability of its own, and the two actions
that they run. Written in PHP it would be a menu registration, a capability
check, escaping in each cell, a nonce field, an admin_post_ handler that
checks nonce, capability, values and the post that the form names, a
redirect, and a notice. The compiled wphx CLI given as the first argument builds it,
and refuses the rewritten plans of PLAN_TAMPERING.

In WordPress 7.0, over HTTP, as an editor (who has edit_others_posts):

- the page is below Tools with the declared title, and each row is the
  HTML written by hand below, with a hostile title escaped;
- sending a row's form stores the due date, also with quotes and a
  backslash, and the box, with Posts.update, which core's REST API shows
  too; WordPress redirects to the page, which shows the action's answer in
  core's notice markup once, to that user only;
- an answer of the type Error shows an error notice, and nothing changed;
- a value that the form cannot send answers 400 and changes nothing;
- a task that is missing, deleted or in the trash, a post of another type,
  and a task that the user may not edit all get the same 403, byte for byte,
  and change nothing;
- the button that needs a capability of its own, clear_dates, answers 403 to
  the editor and works for the administrator, whom the lane gave it.

The plugin names a custom capability (Capability.custom) in every place that
takes one: that button, a second page, a REST route, a notice and a post
meta field. So its build shows that the PHP quality gate knows them, and
CUSTOM_CAPABILITIES are the places where a user who has the capability gets
in and one who does not is refused. A plan whose route has a misspelt
WordPress capability instead still fails the gate.

ATTACKS lists what must not work: a missing and a forged nonce, a user
without the capability who has a right nonce, a value of another type, each
post that the form must not name, an action without its own capability, and
hostile text in the table and in the notice. Each attack fails on the
generated plugin, and succeeds on a copy in which the one check that stops
it is taken out, which shows that the lane would see that check missing. For a
post that the form must not name, the function of the action then runs with
it. For a deleted post there is nothing to run it with, so that request ends
in a PHP error instead of the refusal.

In Chromium (plugin-admin-page-playwright.mjs): axe finds nothing in the
page's own markup, and the forms and the notice work from the keyboard alone.

usage: test-plugin-admin-page.py <compiled-wphx-runtime>
"""

from __future__ import annotations

import html
import json
import re
import subprocess
import sys
import tempfile
import time
from importlib import import_module
from pathlib import Path

SCRIPT_DIRECTORY = Path(__file__).resolve().parent
sys.path.insert(0, str(SCRIPT_DIRECTORY))
plugin_blocks = import_module("test-plugin-blocks")
settings = import_module("test-plugin-settings")
Browser = settings.Browser
WordPressSite = settings.WordPressSite
require = settings.require
run = settings.run

ROOT = settings.ROOT
SLUG = "task-board"
ACTION = "task-board-reschedule"
CLEAR = "task-board-clear-date"
PAGE = "/wp-admin/tools.php?page=task-board-task-page"
PAGE_URL = "http://wordpresshx.test" + PAGE
PASSWORD = "wordpresshx-test-only"
EDITOR = ("wordpresshx_editor", PASSWORD)
AUTHOR = ("wordpresshx_author", PASSWORD)
REVIEWER = ("wordpresshx_reviewer", PASSWORD)
PROBE = "/opt/wordpresshx/plugin-admin-page-wordpress.php"
HOSTILE_TITLE = 'A <script>alert(1)</script> & "roof"'
ESCAPED_TITLE = "A &lt;script&gt;alert(1)&lt;/script&gt; &amp; &quot;roof&quot;"

# The plugin, as an author writes it.
SOURCES = {
    "Site.hx": """package task.board;

import task.board.markup.TaskPage;
import task.board.markup.TaskTotals;
import wordpresshx.WordPress;

final class Site {
\tpublic static final definition = WordPress.plugin({
\t\tpostTypes: [PostTypes.of(Task, {auth: {estimate: Capability.custom("estimate_tasks")}})],
\t\troutes: [Rest.get("/totals", UserCan(Capability.custom("count_tasks")), Tasks.totals)],
\t\tnotices: [AdminNotice.of(Tasks.reminder, {capability: Capability.custom("read_reminders"), screens: [Dashboard]})],
\t\tadminPages: [
\t\t\tAdminPage.of(TaskPage.render, {
\t\t\t\ttitle: "Task review",
\t\t\t\tcapability: EditOthersPosts,
\t\t\t\tload: Tasks.open,
\t\t\t\tactions: [Tasks.reschedule, {run: Tasks.clear, capability: Capability.custom("clear_dates")}]
\t\t\t}),
\t\t\tAdminPage.of(TaskTotals.render, {title: "Task totals", capability: Capability.custom("view_totals"), load: Tasks.totals})
\t\t]
\t});
}
""",
    "Task.hx": """package task.board;

/** A task, with its post meta. */
@:structInit final class Task {
\tpublic final due = "";
\tpublic final notify = false;
\tpublic final estimate = 0;
}
""",
    "Reschedule.hx": """package task.board;

import wordpresshx.api.PostOf;

/** What the form in each row of the task review sends. */
@:structInit final class Reschedule {
\tpublic final task:PostOf<Task>;
\tpublic final due:String;
\tpublic final notify:Bool;
}
""",
    "ClearDate.hx": """package task.board;

import wordpresshx.api.PostOf;

/** What the Clear button in each row of the task review sends. */
@:structInit final class ClearDate {
\tpublic final task:PostOf<Task>;
}
""",
    "TaskRow.hx": """package task.board;

/** One row of the task review. */
typedef TaskRow = {
\tfinal id:Int;
\tfinal title:String;
\tfinal due:String;
\tfinal notify:Bool;
}
""",
    "TaskTotal.hx": """package task.board;

/** What the totals page and the REST route show. */
typedef TaskTotal = {
\tfinal count:Int;
}
""",
    "Tasks.hx": """package task.board;

import wordpresshx.ActionResult;
import wordpresshx.api.Posts;

private enum Change {
\tCleared;
\tKept;
}

/** What the task review reads and changes. Its functions end in a complete `switch` in each way that `wphx build` once refused (wordpresshx-7x6j). */
final class Tasks {
\tpublic static function totals():TaskTotal {
\t\treturn {count: Posts.list(Task, {perPage: 20}).length};
\t}

\tpublic static function reminder():String {
\t\treturn "Review the tasks before Friday.";
\t}

\tpublic static function open():Array<TaskRow> {
\t\tfinal found = Posts.list(Task, {perPage: 20, orderBy: Title, order: Asc});
\t\treturn [
\t\t\tfor (task in found)
\t\t\t\t{id: task.id, title: task.title, due: task.meta.due, notify: task.meta.notify}
\t\t];
\t}

\tpublic static function reschedule(form:Reschedule):ActionResult {
\t\tif (form.due == "") {
\t\t\treturn {type: Error, message: 'Give ${form.task.title} a due date.'};
\t\t}
\t\treturn switch Posts.update(form.task, {meta: {due: form.due, notify: form.notify}}) {
\t\t\tcase Updated(task): {type: Success, message: '${task.title} is due ${task.meta.due}.'};
\t\t\tcase Refused(_): {type: Error, message: 'You may not change ${form.task.title}.'};
\t\t\tcase Failed(_): {type: Error, message: '${form.task.title} could not be saved.'};
\t\t};
\t}

\tpublic static function clear(form:ClearDate):ActionResult {
\t\tswitch Posts.update(form.task, {meta: {due: ""}}) {
\t\t\tcase Updated(_):
\t\t\t\treturn {type: Success, message: said(Cleared, form)};
\t\t\tcase Refused(_) | Failed(_):
\t\t\t\treturn {type: Error, message: said(Kept, form)};
\t\t}
\t}

\tstatic function said(change:Change, form:ClearDate):String {
\t\tif (form.task.title == "") {
\t\t\treturn "The task has no title.";
\t\t} else {
\t\t\ttry {
\t\t\t\treturn switch change {
\t\t\t\t\tcase Cleared: '${form.task.title} was due ${form.task.meta.due}.';
\t\t\t\t\tcase Kept: '${form.task.title} was not changed.';
\t\t\t\t};
\t\t\t} catch (error:haxe.Exception) {
\t\t\t\treturn error.message;
\t\t\t}
\t\t}
\t}
}
""",
    "markup/TaskTotals.hx": """package task.board.markup;

import task.board.TaskTotal;
import wordpress.hx.hxx.ServerMarkup;

/** Tools > Task totals. */
final class TaskTotals {
\tpublic static function render(totals:TaskTotal):ServerMarkup {
\t\treturn <p>{totals.count} tasks in all</p>;
\t}
}
""",
    "markup/TaskPage.hx": """package task.board.markup;

import task.board.ClearDate;
import task.board.Reschedule;
import task.board.TaskRow;
import wordpress.hx.hxx.ServerMarkup;
import wordpresshx.WordPress.AdminPage;

/** Tools > Task review: one row for each task, with a form that changes it. */
final class TaskPage {
\tpublic static function render(tasks:Array<TaskRow>):ServerMarkup {
\t\treturn <table class="widefat striped">
\t\t\t<caption>Tasks by title</caption>
\t\t\t<thead><tr><th scope="col">Task</th><th scope="col">Due</th></tr></thead>
\t\t\t<tbody>
\t\t\t\t<for {task in tasks}>
\t\t\t\t\t<tr>
\t\t\t\t\t\t<th scope="row">{task.title}</th>
\t\t\t\t\t\t<td>
\t\t\t\t\t\t\t<form action={AdminPage.action(Reschedule)} aria-label={task.title}>
\t\t\t\t\t\t\t\t<input type="hidden" name="task" value={task.id}/>
\t\t\t\t\t\t\t\t<input type="text" name="due" value={task.due} aria-label="Due date"/>
\t\t\t\t\t\t\t\t<label>
\t\t\t\t\t\t\t\t\t<if {task.notify}>
\t\t\t\t\t\t\t\t\t\t<input type="checkbox" name="notify" value="1" checked/>
\t\t\t\t\t\t\t\t\t<else>
\t\t\t\t\t\t\t\t\t\t<input type="checkbox" name="notify" value="1"/>
\t\t\t\t\t\t\t\t\t</if>
\t\t\t\t\t\t\t\t\tNotify
\t\t\t\t\t\t\t\t</label>
\t\t\t\t\t\t\t\t<button class="button">Save</button>
\t\t\t\t\t\t\t</form>
\t\t\t\t\t\t\t<form action={AdminPage.action(ClearDate)}>
\t\t\t\t\t\t\t\t<input type="hidden" name="task" value={task.id}/>
\t\t\t\t\t\t\t\t<button class="button" aria-label={'Clear the date of ${task.title}'}>Clear</button>
\t\t\t\t\t\t\t</form>
\t\t\t\t\t\t</td>
\t\t\t\t\t</tr>
\t\t\t\t</for>
\t\t\t</tbody>
\t\t</table>;
\t}
}
""",
}


def build_plugin(runtime_root: Path, parent: Path) -> Path:
    cli = ["node", str(runtime_root.resolve() / "index.js")]
    run([*cli, "new", "plugin", SLUG, "--project", str(parent), "--json"])
    project = parent / SLUG
    for name, source in SOURCES.items():
        path = project / "src/task/board" / name
        path.parent.mkdir(exist_ok=True)
        path.write_text(source, encoding="utf-8")
    built = subprocess.run([*cli, "build", "--project", str(project), "--json"], text=True, capture_output=True, check=False)
    require(built.returncode == 0, f"wphx build failed ({built.returncode}):\n{built.stdout}\n{built.stderr}")
    events = [json.loads(line) for line in built.stdout.splitlines()]
    quality = next(event for event in events if event.get("stage") == "format-and-static-check" and event.get("event") == "stage-completed")
    require(quality["status"] == "passed", f"generated PHP quality gate did not pass: {quality!r}")
    reject_tampered_plans(cli, project)
    return project / "build/wordpress" / SLUG


# Rewrites of the plan that a project macro could make after Haxe typed the source: (text in the plan, replacement, the
# diagnostic's code, a part of its message). The plan reader refuses those with WPHX3301, and the private compile, which
# sees the declaration, the form class and the action, the others. Without these, a rewritten plan could weaken what the PHP checks.
PLAN_TAMPERING = (
    ('"capability":"edit_others_posts"', '"capability":"exist"', "WPHX3301",
     "plugin admin page task-board-task-page capability exist is not one that some users have"),
    ('"slug":"task-board-task-page"', '"slug":"options-general"', "WPHX3301", "does not have the one slug that its body's class name gives"),
    ('"title":"Task review"', '"title":"<b>Tasks</b>"', "WPHX3301", "admin page title is outside the plain-text alphabet"),
    ('"name":"task-board-reschedule"', '"name":"heartbeat"', "WPHX3301", "does not have the one name that its form class gives"),
    ('"name":"due","type":"String"', '"name":"action","type":"String"', "WPHX3301", "field action is not a unique form field name"),
    ('"strings":["success","info","warning","error"]', '"strings":["success"]', "WPHX3301",
     "function must take its form class and return an ActionResult"),
    # A plan without the check of the post, or with one of another post type.
    ('"name":"task","type":"PostOf<task.board.Task>"', '"name":"task","type":"Int"', "WPHX7005",
     "The plugin plan has the fields `task:Int,due:String,notify:Bool` for the form class `task.board.Reschedule`"),
    ('"name":"task","type":"PostOf<task.board.Task>"', '"name":"task","type":"PostOf<task.board.Tasks>"', "WPHX3301",
     "field task names task.board.Tasks, which is not a post type class of the plugin"),
    # The same class with the posts of another plugin.
    ('"name":"task_board_task","namedType":false', '"name":"product","namedType":true', "WPHX7005",
     "checks admin pages with `task.board.Task=product`, but `WordPress.plugin` declares `task.board.Task=task_board_task`"),
    ('"capability":"clear_dates"', '"capability":"exist"', "WPHX3301",
     "plugin admin action task-board-clear-date capability exist is not one that some users have"),
    ('"capability":"clear_dates"', '"capability":null', "WPHX7005",
     "checks admin pages with `task-board-clear-date=-`, but `WordPress.plugin` declares `task-board-clear-date=clear_dates`"),
    ('"capability":"edit_others_posts"', '"capability":"read"', "WPHX7005",
     "checks admin pages with `task-board-task-page=read`, but `WordPress.plugin` declares `task-board-task-page=edit_others_posts`"),
    # The gate knows the names that the plugin declares, and not a misspelt WordPress capability.
    ('"capability":"count_tasks"', '"capability":"manage_option"', "WPHX3400", 'Found unknown capability "manage_option"'),
    ('"methodName":"reschedule"', '"methodName":"open"', "WPHX7005", "The plugin plan calls `task.board.Tasks.open("),
)


def reject_tampered_plans(cli: list[str], project: Path) -> None:
    published = settings.tree(project / "build")

    def reject(copy: Path, case: tuple[str, str, str, str]) -> None:
        original, replacement, code, message = case
        source_root = copy / "src/task/board"
        (source_root / "Tamper.hx").write_text(settings.TAMPER_MACRO.replace("greeting.settings", SLUG.replace("-", ".")), encoding="utf-8")
        rewrite = f"@:build(task.board.Tamper.install('{original}', '{replacement}'))\nfinal class Site {{"
        (source_root / "Site.hx").write_text(SOURCES["Site.hx"].replace("final class Site {", rewrite), encoding="utf-8")
        built = subprocess.run([*cli, "build", "--project", str(copy), "--json"], text=True, capture_output=True, check=False)
        events = map(json.loads, built.stdout.splitlines())
        found = [event["payload"]["diagnostic"] for event in events if event.get("event") == "diagnostic"]
        require(
            built.returncode == 6 and [item["code"] for item in found] == [code] and message in found[0]["message"],
            f"the plan with {replacement} was not refused as expected:\n{built.stdout}\n{built.stderr}",
        )
        require(settings.tree(copy / "build") == published, f"the plan with {replacement} changed the published plugin")

    plugin_blocks.plugin_production.on_project_copies(project, PLAN_TAMPERING, reject)


def row(task: int, title: str, due: str, notify: bool) -> str:
    """The HTML of one row, before its nonce's value; `title` and `due` are already escaped."""
    return (
        f'<tr><th scope="row">{title}</th><td>'
        f'<form method="post" action="http://wordpresshx.test/wp-admin/admin-post.php" aria-label="{title}">'
        f'<input type="hidden" name="action" value="{ACTION}"><input type="hidden" name="_wpnonce" value="NONCE">'
        f'<input type="hidden" name="task" value="{task}">'
        f'<input type="text" name="due" value="{due}" aria-label="Due date">'
        f'<label><input type="checkbox" name="notify" value="1"{" checked" if notify else ""}>Notify</label>'
        '<button class="button">Save</button></form>'
        '<form method="post" action="http://wordpresshx.test/wp-admin/admin-post.php">'
        f'<input type="hidden" name="action" value="{CLEAR}"><input type="hidden" name="_wpnonce" value="NONCE">'
        f'<input type="hidden" name="task" value="{task}">'
        f'<button class="button" aria-label="Clear the date of {title}">Clear</button></form></td></tr>'
    )


def notice(kind: str, text: str) -> str:
    """Core's wp_admin_notice() markup with a role that a screen reader announces; `text` is already escaped."""
    role = {"success": "status", "error": "alert"}[kind]
    return f'<div class="notice notice-{kind} is-dismissible" role="{role}"><p>{text}</p></div>'


def page_nonce(content: str) -> str:
    found = re.search(r'name="_wpnonce" value="([0-9a-f]{10})"', content)
    require(found is not None, "the page has no nonce field")
    return found.group(1)


def without_nonces(content: str) -> str:
    return re.sub(r'(name="_wpnonce" value=")[0-9a-f]{10}"', r'\1NONCE"', content)


class Lane:
    """The installed plugin, its users, and the posts that they name."""

    def __init__(self, site: WordPressSite, plugin: Path, scratch: Path) -> None:
        self.site = site
        self.plugin = plugin
        self.scratch = scratch
        install = site.php("/opt/wordpresshx/install.php")
        require(install["installed"] is True, f"unexpected install: {install!r}")
        site.copy(plugin, f"/var/www/html/wp-content/plugins/{SLUG}")
        run([*site.compose, "exec", "--no-TTY", "wordpress-mysql", "mkdir", "-p", "/var/www/html/wp-content/mu-plugins"])
        site.copy(SCRIPT_DIRECTORY / "plugin-admin-page-nonce-mu-plugin.php", "/var/www/html/wp-content/mu-plugins/wphx-nonce.php")
        site.copy(ROOT / "compiler/wordpress/runtime/activate-plugin.php", "/opt/wordpresshx/activate-plugin.php")
        site.copy(SCRIPT_DIRECTORY / "plugin-admin-page-wordpress.php", PROBE)
        activation = site.php("/opt/wordpresshx/activate-plugin.php", f"{SLUG}/{SLUG}.php", "Task\\Board\\Bootstrap")
        require(activation.get("active") is True and activation.get("error") is None, f"plugin did not activate cleanly: {activation!r}")
        tasks = site.php(PROBE, "setup")
        self.hostile: int = tasks["hostile"]
        self.own: int = tasks["own"]
        self.draft: int = tasks["draft"]
        self.unpublished: list[int] = [tasks["pending"], tasks["private"], tasks["scheduled"]]
        self.archived: int = tasks["archived"]
        self.post: int = tasks["post"]
        self.trashed: int = tasks["trashed"]
        self.deleted: int = tasks["deleted"]
        self.editor = Browser(site.port())
        self.editor.log_in(EDITOR)
        self.author = Browser(site.port())
        self.author.log_in(AUTHOR)
        self.reviewer = Browser(site.port())
        self.reviewer.log_in(REVIEWER)
        self.admin = Browser(site.port())
        self.admin.log_in(settings.ADMIN)

    def task(self, post: int) -> object:
        return self.site.php(PROBE, "task", str(post))

    def reset(self, post: int) -> None:
        self.site.php(PROBE, "reset", str(post))

    def nonce(self, browser: Browser, action: str = ACTION) -> str:
        """A right nonce of the user's own, also for one who cannot open the page."""
        _status, _location, content = browser.request("GET", f"/wp-admin/profile.php?wphx_nonce={action}")
        require(re.fullmatch(r"nonce:[0-9a-f]{10}", content) is not None, f"no nonce: {content[:200]}")
        return content.removeprefix("nonce:")

    def send(self, browser: Browser, nonce: str | None, fields: list[tuple[str, str]], action: str = ACTION) -> tuple[int, str, str]:
        sent = [("action", action), *([] if nonce is None else [("_wpnonce", nonce)]), *fields]
        return browser.request("POST", "/wp-admin/admin-post.php", sent)


def due_fields(task: int | str, due: str) -> list[tuple[str, str]]:
    return [("task", str(task)), ("due", due)]


CHANGED = "2026-12-24"


def missing_nonce(lane: Lane) -> bool:
    lane.send(lane.editor, None, due_fields(lane.own, CHANGED))
    return lane.task(lane.own)["due"] == CHANGED


def forged_nonce(lane: Lane) -> bool:
    # A right nonce, but of another user.
    lane.send(lane.editor, lane.nonce(lane.author), due_fields(lane.own, CHANGED))
    return lane.task(lane.own)["due"] == CHANGED


def wrong_user_acts(lane: Lane) -> bool:
    # The author may edit this task, and the nonce is the author's own: only the page's capability says no.
    lane.send(lane.author, lane.nonce(lane.author), due_fields(lane.own, CHANGED))
    return lane.task(lane.own)["due"] == CHANGED


def wrong_user_opens(lane: Lane) -> bool:
    _status, _location, content = lane.author.request("GET", PAGE)
    return "Tasks by title" in content


def mistyped_value(lane: Lane) -> bool:
    lane.send(lane.editor, lane.nonce(lane.editor), due_fields(f"{lane.own}abc", CHANGED))
    return lane.task(lane.own)["due"] == CHANGED


def reaches_action(lane: Lane, browser: Browser, post: int) -> bool:
    # The user's nonce and values are right; the post is one that the form must not name. Without the generated check
    # the action's function runs with it. What the function then writes, Posts.update checks once more
    # (test-plugin-content.py), so the task's due date alone would not show this check missing.
    status, _location, _content = lane.send(browser, lane.nonce(browser), due_fields(post, CHANGED))
    return status == 302


def post_not_editable(lane: Lane) -> bool:
    return reaches_action(lane, lane.reviewer, lane.own)


def post_of_another_type(lane: Lane) -> bool:
    return reaches_action(lane, lane.editor, lane.post)


def post_in_the_trash(lane: Lane) -> bool:
    return reaches_action(lane, lane.editor, lane.trashed)


def deleted_post(lane: Lane) -> bool:
    # Without the check the request ends in a PHP error instead of the refusal.
    _status, _location, content = lane.send(lane.editor, lane.nonce(lane.editor), due_fields(lane.deleted, CHANGED))
    return "must be of type object, null given" in content


def action_without_its_capability(lane: Lane) -> bool:
    # The editor may open the page and edit the task.
    lane.send(lane.editor, lane.nonce(lane.editor, CLEAR), [("task", str(lane.own))], CLEAR)
    return lane.task(lane.own)["due"] == ""


def hostile_title(lane: Lane) -> bool:
    _status, _location, content = lane.editor.request("GET", PAGE)
    return "<script>alert(1)</script>" in content


def hostile_notice(lane: Lane) -> bool:
    lane.send(lane.editor, lane.nonce(lane.editor), due_fields(lane.own, '<b class="hostile">now</b>'))
    _status, _location, content = lane.editor.request("GET", PAGE)
    require("Paint the fence is due" in content, "the page does not show the action's answer")
    return '<b class="hostile">' in content


BRIDGE = "includes/PrivateBridge.php"
TASK_PAGE = "includes/markup/modules/4_task/5_board/6_markup/8_TaskPage/8_TaskPage.php"
NONCE_CHECK = f"\t\t\\check_admin_referer( '{ACTION}' );\n"
CAPABILITY = "'edit_others_posts'"
# How the compiled Posts.find reads one row; the directory's name comes from the project.
READS = "private/wordpresshx/runtime/wphx_internal/*/wordpresshx/api/_php/PhpTypedReads.php"

# (attack, the one file that matches and the checks that stop it, what the weakened copy has there instead). Each text occurs in the
# generated file exactly as often as the last number says.
ATTACKS = (
    (missing_nonce, BRIDGE, NONCE_CHECK, "", 1),
    (forged_nonce, BRIDGE, NONCE_CHECK, "", 1),
    # The capability of the menu entry, of the page method and of the two actions.
    (wrong_user_acts, BRIDGE, CAPABILITY, "'read'", 4),
    (wrong_user_opens, BRIDGE, CAPABILITY, "'read'", 4),
    (mistyped_value, BRIDGE, "if ( ! ( 'POST' === ", "if ( false && ! ( 'POST' === ", 2),
    (post_not_editable, BRIDGE, "\\current_user_can( 'edit_post', $id ) ?", "true ?", 1),
    (post_of_another_type, READS, ' || ($postTypes->indexOf(PhpPosts::text(PhpPosts::field($fields, "post_type"))) < 0)', "", 1),
    (post_in_the_trash, READS, " || ($status === null) || ($postTypes", " || ($postTypes", 1),
    (deleted_post, BRIDGE, "if ( null === $post_task ) {", "if ( false ) {", 2),
    (action_without_its_capability, BRIDGE, " || ! \\current_user_can( 'clear_dates' )", "", 1),
    (hostile_title, TASK_PAGE, "\\esc_html( $task['title'] )", "$task['title']", 1),
    (hostile_notice, BRIDGE, "\\esc_html( $result['message'] )", "$result['message']", 1),
)


def check_attacks(lane: Lane) -> list[str]:
    """Each attack fails on the generated plugin and succeeds on its weakened copy."""
    for attack, *_ in ATTACKS:
        lane.reset(lane.own)
        require(not attack(lane), f"the attack {attack.__name__} succeeded")
    for attack, pattern, check, weaker, count in ATTACKS:
        matching = sorted(lane.plugin.glob(pattern))
        require(len(matching) == 1, f"the plugin has {len(matching)} files {pattern}")
        name = matching[0].relative_to(lane.plugin)
        generated = matching[0].read_text(encoding="utf-8")
        require(generated.count(check) == count, f"{name} has {generated.count(check)} times {check!r}")
        weakened = lane.scratch / "weakened.php"
        weakened.write_text(generated.replace(check, weaker), encoding="utf-8")
        target = f"/var/www/html/wp-content/plugins/{SLUG}/{name}"
        lane.site.copy(weakened, target)
        # Apache's OPcache looks at a file again after two seconds. The same
        # wait covers the file that the attack before this one restored.
        time.sleep(3)
        lane.reset(lane.own)
        require(attack(lane), f"the attack {attack.__name__} still fails on the weakened copy, so the lane does not prove the check")
        lane.site.copy(lane.plugin / name, target)
    time.sleep(3)
    lane.reset(lane.own)
    return [attack.__name__ for attack, *_ in ATTACKS]


def check_page(lane: Lane) -> None:
    status, _location, content = lane.editor.request("GET", PAGE)
    require(status == 200, f"the editor got {status} for the page")
    require("<title>Task review &lsaquo; " in content, "the browser title differs")
    require("<a href='tools.php?page=task-board-task-page'" in content and ">Task review</a>" in content, "the Tools menu entry is missing")
    expected = (
        '<div class="wrap"><h1>Task review</h1><table class="widefat striped"><caption>Tasks by title</caption>'
        '<thead><tr><th scope="col">Task</th><th scope="col">Due</th></tr></thead><tbody>'
        + row(lane.hostile, ESCAPED_TITLE, "2026-01-01", False)
        + row(lane.own, "Paint the fence", "2026-01-01", False)
        + "</tbody></table></div>"
    )
    require(expected in without_nonces(content), f"the page's body differs:\n{without_nonces(content)}")
    status, _location, content = lane.author.request("GET", PAGE)
    require(status == 403 and "Sorry, you are not allowed to access this page." in content, f"the author got {status} for the page")


def check_action(lane: Lane) -> None:
    _status, _location, content = lane.editor.request("GET", PAGE)
    nonce = page_nonce(content)
    due = "O'Brien's \"24\" \\ <i>"
    status, location, content = lane.send(lane.editor, nonce, [*due_fields(lane.hostile, due), ("notify", "1")])
    require((status, location, content) == (302, PAGE_URL, ""), f"the form answered {status} {location!r}:\n{content}")
    stored = lane.task(lane.hostile)
    require(stored == {"due": due, "notify": "1"}, f"the action stored {stored!r}")
    # The published task through core's own REST API, as a visitor.
    status, _location, content = Browser(lane.site.port()).request("GET", f"/?rest_route=/wp/v2/task_board_task/{lane.hostile}")
    require(
        status == 200 and json.loads(content)["meta"] == {"_task_board_due": due, "_task_board_notify": True, "_task_board_estimate": 0},
        f"core REST answered {status}: {content[:500]}",
    )
    # The answer waits for the editor, not for the next user who opens the page.
    _status, _location, content = lane.admin.request("GET", PAGE)
    require("Tasks by title" in content and " is due " not in content, "another user sees the action's answer")
    _status, _location, content = lane.editor.request("GET", PAGE)
    escaped = html.escape(due).replace("&#x27;", "&#039;")
    require(notice("success", f"{ESCAPED_TITLE} is due {escaped}.") in content, f"the page does not show the action's answer:\n{content}")
    require(row(lane.hostile, ESCAPED_TITLE, escaped, True) in without_nonces(content), "the row does not show the new values")
    _status, _location, content = lane.editor.request("GET", PAGE)
    require(" is due " not in content, "the page shows the answer twice")
    # An unticked box is not sent.
    lane.send(lane.editor, nonce, due_fields(lane.hostile, "2026-01-01"))
    stored = lane.task(lane.hostile)
    require(stored == {"due": "2026-01-01", "notify": "0"}, f"an unticked box stored {stored!r}")
    lane.editor.request("GET", PAGE)
    status, location, _content = lane.send(lane.editor, nonce, due_fields(lane.own, ""))
    require((status, location) == (302, PAGE_URL), f"the form answered {status} {location!r}")
    _status, _location, content = lane.editor.request("GET", PAGE)
    require(notice("error", "Give Paint the fence a due date.") in content, "the page does not show the action's error")
    require(lane.task(lane.own)["due"] == "2026-01-01", "a refused change was stored")
    # The reviewer may edit this task, a draft, and no published one.
    status, location, _content = lane.send(lane.reviewer, lane.nonce(lane.reviewer), due_fields(lane.draft, CHANGED))
    require((status, location) == (302, PAGE_URL), f"the reviewer's form answered {status} {location!r}")
    require(lane.task(lane.draft)["due"] == CHANGED, "the reviewer's own draft did not change")
    for task in lane.unpublished:
        status, location, _content = lane.send(lane.editor, nonce, due_fields(task, CHANGED))
        require((status, location) == (302, PAGE_URL), f"the form for the unpublished task {task} answered {status} {location!r}")
        require(lane.task(task)["due"] == CHANGED, f"the unpublished task {task} did not change")
    lane.editor.request("GET", PAGE)
    # The action's function gets the post with its meta, as it was before the change.
    status, location, _content = lane.send(lane.admin, lane.nonce(lane.admin, CLEAR), [("task", str(lane.own))], CLEAR)
    require((status, location) == (302, PAGE_URL), f"the administrator's Clear answered {status} {location!r}")
    require(lane.task(lane.own)["due"] == "", "Clear did not clear the due date")
    _status, _location, content = lane.admin.request("GET", PAGE)
    require(notice("success", "Paint the fence was due 2026-01-01.") in content, "the page does not show the answer of Clear")
    lane.reset(lane.own)


def opens_totals(lane: Lane, browser: Browser) -> bool:
    status, _location, content = browser.request("GET", "/wp-admin/tools.php?page=task-board-task-totals")
    require((status == 200) == (" tasks in all</p>" in content) and status in (200, 403), f"the totals page answered {status}")
    return status == 200


def reads_route(lane: Lane, browser: Browser) -> bool:
    status, _location, content = browser.request("GET", f"/?rest_route=/task-board/v1/totals&_wpnonce={lane.nonce(browser, 'wp_rest')}")
    require(status == 403 or (status == 200 and json.loads(content)["count"] > 0), f"the route answered {status}: {content[:300]}")
    return status == 200


def sees_notice(_lane: Lane, browser: Browser) -> bool:
    status, _location, content = browser.request("GET", "/wp-admin/index.php")
    require(status == 200, f"the dashboard answered {status}")
    return "Review the tasks before Friday." in content


def writes_estimate(lane: Lane, browser: Browser) -> bool:
    # The author and the editor may both edit this task.
    path = f"/?rest_route=/wp/v2/task_board_task/{lane.own}&_wpnonce={lane.nonce(browser, 'wp_rest')}"
    status, _location, content = browser.request("POST", path, [("meta[_task_board_estimate]", "3")])
    require(status == 403 or (status == 200 and json.loads(content)["meta"]["_task_board_estimate"] == 3), f"core REST answered {status}: {content[:300]}")
    return status == 200


# The places that need a custom capability which the lane gave the editor and nobody else; check_action and
# check_refusals show the fifth, the Clear button.
CUSTOM_CAPABILITIES = (opens_totals, reads_route, sees_notice, writes_estimate)


def check_custom_capabilities(lane: Lane) -> None:
    for allowed in CUSTOM_CAPABILITIES:
        require(not allowed(lane, lane.author), f"{allowed.__name__}: the author, who does not have the capability, was not refused")
        require(allowed(lane, lane.editor), f"{allowed.__name__}: the editor, who has the capability, was refused")


def check_refusals(lane: Lane) -> None:
    """The answers to what the form cannot send, each of which changes nothing."""
    nonce = lane.nonce(lane.editor)
    own = str(lane.own)
    refused = "The form was not saved, because a value is missing or is not of the kind that the page expects."
    for fields in (
        [("task", own)],
        [("due", CHANGED)],
        [("task", own), ("due[]", CHANGED)],
        [*due_fields(own, CHANGED), ("notify", "yes")],
        due_fields("0" + own, CHANGED),
        due_fields("2147483648", CHANGED),
    ):
        status, _location, content = lane.send(lane.editor, nonce, fields)
        require(status == 400 and refused in content, f"{fields!r} answered {status}")
    # A link with a right nonce and right values sends no form.
    status, _location, _content = lane.editor.request("GET", f"/wp-admin/admin-post.php?action={ACTION}&_wpnonce={nonce}&task={own}&due={CHANGED}")
    require(status == 400, f"a link that names the action answered {status}")
    for sent, answer in ((None, "The link you followed has expired."), (lane.nonce(lane.author), "The link you followed has expired.")):
        status, _location, content = lane.send(lane.editor, sent, due_fields(own, CHANGED))
        require(status == 403 and answer in content, f"the nonce {sent!r} answered {status}")
    status, _location, content = lane.send(lane.author, lane.nonce(lane.author), due_fields(own, CHANGED))
    require(status == 403 and "Sorry, you are not allowed to do this." in content, f"the author's form answered {status}")
    status, _location, content = lane.send(lane.editor, lane.nonce(lane.editor, CLEAR), [("task", own)], CLEAR)
    require(status == 403 and "Sorry, you are not allowed to do this." in content, f"the editor's Clear answered {status}")
    check_refused_posts(lane)
    status, _location, _content = lane.send(Browser(lane.site.port()), nonce, due_fields(own, CHANGED))
    require(status == 400, f"a visitor's form answered {status}")
    stored = lane.task(lane.own)
    require(stored == {"due": "2026-01-01", "notify": False}, f"a refused form changed the task: {stored!r}")


def check_refused_posts(lane: Lane) -> None:
    """One answer for every post that the form must not name, so it does not tell which of them exist."""
    kept = {post: lane.task(post) for post in (lane.own, lane.post, lane.trashed, lane.archived)}
    answers = {}
    for name, browser, task in (
        ("not editable", lane.reviewer, lane.own),
        ("of another type", lane.editor, lane.post),
        ("in the trash", lane.editor, lane.trashed),
        ("of another plugin's status", lane.editor, lane.archived),
        ("deleted", lane.editor, lane.deleted),
        ("missing", lane.editor, 999999),
        ("missing, for the reviewer", lane.reviewer, 999999),
        ("0", lane.editor, 0),
        ("-1", lane.editor, -1),
    ):
        status, _location, answers[name] = lane.send(browser, lane.nonce(browser), due_fields(task, CHANGED))
        require(status == 403, f"a task that is {name} answered {status}")
    refused = "Nothing was changed, because the item does not exist or you are not allowed to edit it."
    require(refused in answers["missing"], f"the answer differs:\n{answers['missing']}")
    require(set(answers.values()) == {answers["missing"]}, "the answer tells why the task was refused")
    for post, stored in kept.items():
        require(lane.task(post) == stored, f"a refused form changed the post {post}")


def run_browser(lane: Lane) -> None:
    settings.run_playwright(lane.site, lane.scratch, "plugin-admin-page-playwright.mjs", PAGE_URL)
    # What the page saved before its last form, which the action refused.
    require(lane.task(lane.own) == {"due": "2027-02-03", "notify": "1"}, "the keyboard did not change the task")


def main() -> None:
    if len(sys.argv) != 2:
        raise SystemExit("usage: test-plugin-admin-page.py <compiled-wphx-runtime>")
    with tempfile.TemporaryDirectory(prefix="wordpresshx-admin-page-") as raw:
        scratch = Path(raw)
        runtime_root = plugin_blocks.private_runtime(Path(sys.argv[1]), scratch)
        projects = scratch / "projects"
        projects.mkdir()
        plugin = build_plugin(runtime_root, projects)
        with WordPressSite(f"wordpresshx-admin-{scratch.name[-8:].lower()}") as site:
            lane = Lane(site, plugin, scratch)
            check_page(lane)
            check_action(lane)
            check_custom_capabilities(lane)
            check_refusals(lane)
            attacks = check_attacks(lane)
            run_browser(lane)
    print(json.dumps({"attacksRefused": attacks, "outcome": "passed"}, sort_keys=True))


if __name__ == "__main__":
    main()
