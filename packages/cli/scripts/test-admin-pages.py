#!/usr/bin/env python3
"""The compile errors and the generated PHP of admin pages (AdminPage.of, AdminPage.action).

- Each case of MISTAKES changes one thing in the positive fixture
  (test/project-api/src/fixture/admin and its markup package), which must then
  fail at the changed text with the message written here by hand. A second
  change does what the message says, and the fixture must compile again.
- AdminPage.action is compiled as the markup package's compile types it, with
  a class that no action takes.
- The methods that PluginAdminPageAdapter writes for two pages must equal
  test/settings-adapter/expected/AdminPageAdapter.php.txt, which is reviewed
  by hand, and run against recording stand-ins for the WordPress functions.

The behavior in WordPress 7.0 is checked by
scripts/scaffold/test-plugin-admin-page.py.
"""

from __future__ import annotations

import shutil
import subprocess
import sys
import tempfile
from importlib import import_module
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
api = import_module("test-project-api")
sys.path.insert(0, str(api.REPOSITORY / "scripts/lib"))
from parallel_checks import run_checks  # noqa: E402

SITE = "src/fixture/admin/Site.hx"
TASKS = "src/fixture/admin/Tasks.hx"
FORM = "src/fixture/admin/Reschedule.hx"
ARCHIVE_FORM = "src/fixture/admin/ArchiveTask.hx"
TASK_PAGE = "src/fixture/markup/TaskPage.hx"
STATE_PAGE = "src/fixture/markup/ReviewState.hx"
Edit = tuple[str, str, str]

LOAD = "load: Tasks.open,"
ACTIONS = "actions: [Tasks.reschedule, {run: Tasks.archive, capability: ManageOptions}]"
CAPABILITY = "capability: EditOthersPosts,"
ARCHIVE = "public static function archive(form:ArchiveTask):ActionResult {"
RENDER = "public static function render(tasks:Array<TaskRow>):ServerMarkup {"

# case: (the mistake, the file and line of the error, the text it covers, the message, the change that its fix describes).
MISTAKES: dict[str, tuple[Edit, str, int, str, str, Edit]] = {
    "no capability": (
        (SITE, CAPABILITY, ""),
        SITE, 19, "lines 19-24",
        "WPHX7380: `AdminPage.of` names no `capability`, which decides who opens the page and runs its actions. Fix: Name the "
        "capability that a user needs, such as `capability: EditOthersPosts`.",
        (SITE, LOAD, CAPABILITY + LOAD),
    ),
    "an unknown capability": (
        (SITE, "capability: EditOthersPosts", "capability: EditTasks"),
        SITE, 21, "EditTasks",
        # Haxe's own message.
        "Identifier 'EditTasks' is not part of wordpresshx.Capability (Suggestions: EditPosts, EditPages)",
        (SITE, "EditTasks", "EditPosts"),
    ),
    "a capability converted from a string": (
        (SITE, "capability: EditOthersPosts", 'capability: cast "exist"'),
        SITE, 21, 'cast "exist"',
        'WPHX7381: `AdminPage.of` `capability` is `cast "exist"`, not a `Capability` constant or a `Capability.custom` call '
        "written in the call. Fix: Write the capability in the call, such as `capability: ManageOptions`.",
        (SITE, 'cast "exist"', "ManageOptions"),
    ),
    "a capability that every user has": (
        (SITE, "capability: EditOthersPosts", 'capability: Capability.custom("exist")'),
        SITE, 21, 'Capability.custom("exist")',
        "WPHX7382: `AdminPage.of` `capability` is `exist`, which every user has. Fix: Name a capability that some users have and "
        "that is not about one object, such as `capability: EditOthersPosts`.",
        (SITE, 'Capability.custom("exist")', "EditOthersPosts"),
    ),
    "a capability about one post": (
        (SITE, "capability: EditOthersPosts", 'capability: Capability.custom("edit_post")'),
        SITE, 21, 'Capability.custom("edit_post")',
        "WPHX7382: `AdminPage.of` `capability` is `edit_post`, which is about one post, user or other object, and a page names "
        "none. Fix: Name a capability that some users have and that is not about one object, such as "
        "`capability: EditOthersPosts`.",
        (SITE, 'Capability.custom("edit_post")', "EditOthersPosts"),
    ),
    "a misspelt capability of WordPress": (
        (SITE, "capability: EditOthersPosts", 'capability: Capability.custom("edit_other_posts")'),
        SITE, 21, 'Capability.custom("edit_other_posts")',
        "WPHX7242: `Capability.custom` names `edit_other_posts`, which is one letter or swap away from WordPress's `edit_others_posts`. Fix: If you "
        "mean WordPress's, write `EditOthersPosts`; if it is a capability of your own, give it a more distinct name, such as "
        '`Capability.custom("hook_tracer_edit_other_posts")`.',
        (SITE, 'Capability.custom("edit_other_posts")', "EditOthersPosts"),
    ),
    "a capability of the plugin's own, one letter from WordPress's": (
        (SITE, "capability: EditOthersPosts", 'capability: Capability.custom("edit_hosts")'),
        SITE, 21, 'Capability.custom("edit_hosts")',
        "WPHX7242: `Capability.custom` names `edit_hosts`, which is one letter or swap away from WordPress's `edit_posts`. Fix: If you "
        "mean WordPress's, write `EditPosts`; if it is a capability of your own, give it a more distinct name, such as "
        '`Capability.custom("hook_tracer_edit_hosts")`.',
        (SITE, 'custom("edit_hosts")', 'custom("hook_tracer_edit_hosts")'),
    ),
    # edit_notes is two letters from edit_posts, so it passes as the plugin's own.
    "a capability of an action one letter from WordPress's": (
        (SITE, "ManageOptions", 'Capability.custom("edit_costs")'),
        SITE, 23, 'Capability.custom("edit_costs")',
        "WPHX7242: `Capability.custom` names `edit_costs`, which is one letter or swap away from WordPress's `edit_posts`. Fix: If you "
        "mean WordPress's, write `EditPosts`; if it is a capability of your own, give it a more distinct name, such as "
        '`Capability.custom("hook_tracer_edit_costs")`.',
        (SITE, "edit_costs", "edit_notes"),
    ),
    "a user level as the capability of an action": (
        (SITE, "ManageOptions", 'Capability.custom("level_10")'),
        SITE, 23, 'Capability.custom("level_10")',
        "WPHX7241: `Capability.custom` names `level_10`, which is a user level, which WordPress 3.0 replaced with "
        "capabilities. Fix: Write `ManageOptions`.",
        (SITE, 'Capability.custom("level_10")', "ManageOptions"),
    ),
    "an unknown option": (
        (SITE, LOAD, "laod: Tasks.open,"),
        SITE, 22, "Tasks.open",
        "WPHX7007: `AdminPage.of` has no option `laod`. Fix: Rename `laod` to `load`, or remove it.",
        (SITE, "laod", "load"),
    ),
    "one page twice": (
        (SITE, "AdminPage.of(ReviewState.render,", "AdminPage.of(TaskPage.render,"),
        SITE, 25, "TaskPage.render",
        "WPHX7383: The body functions `fixture.markup.TaskPage.render` and `fixture.markup.TaskPage.render` both give their admin "
        "page the slug `hook-tracer-task-page`, which comes from the class name. Fix: Move `fixture.markup.TaskPage.render` into "
        "a class of another name, such as `OtherTaskPage`.",
        (SITE, "AdminPage.of(TaskPage.render, {capability: Cap", "AdminPage.of(ReviewState.render, {capability: Cap"),
    ),
    "a body outside the markup package": (
        (SITE, "AdminPage.of(ReviewState.render,", "AdminPage.of(Tasks.open,"),
        SITE, 25, "Tasks.open",
        "WPHX7037: `AdminPage.of` body `fixture.admin.Tasks.open` is outside the markup package `fixture.markup`, whose markup "
        "escapes every value it prints. Fix: Move `fixture.admin.Tasks.open` into `fixture.markup`.",
        (SITE, "AdminPage.of(Tasks.open,", "AdminPage.of(ReviewState.render,"),
    ),
    # A String is not markup: nothing would escape it.
    "a body that returns text": (
        (STATE_PAGE, ":ServerMarkup {", ":String {"),
        SITE, 25, "ReviewState.render",
        "WPHX7059: `AdminPage.of` body `fixture.markup.ReviewState.render` returns `String`, but the page prints it as HTML as "
        "it is. Fix: Change the return type of `fixture.markup.ReviewState.render` to `ServerMarkup`.",
        (STATE_PAGE, ":String {", ":ServerMarkup {"),
    ),
    "a body without the loaded data": (
        (TASK_PAGE, "render(tasks:Array<TaskRow>)", "render()"),
        SITE, 19, "TaskPage.render",
        "WPHX7385: `AdminPage.of` body `fixture.markup.TaskPage.render` does not take what `fixture.admin.Tasks.open` returns as "
        "its first parameter. Fix: Add `data:Array<fixture.admin.TaskRow>` as the first parameter of "
        "`fixture.markup.TaskPage.render`.",
        (TASK_PAGE, "render()", "render(data:Array<fixture.admin.TaskRow>)"),
    ),
    "a loader in the markup package": (
        (SITE, LOAD, "load: ReviewState.render,"),
        SITE, 22, "ReviewState.render",
        "WPHX7020: `AdminPage.of` loader `fixture.markup.ReviewState.render` is in the markup package `fixture.markup`, which "
        "cannot read WordPress. Fix: Move `fixture.markup.ReviewState.render` out of `fixture.markup`.",
        (SITE, "load: ReviewState.render,", LOAD),
    ),
    "an action without a form": (
        (TASKS, "archive(form:ArchiveTask)", "archive()"),
        SITE, 23, "Tasks.archive",
        "WPHX7386: `AdminPage.of` action `fixture.admin.Tasks.archive` takes no parameter, but the page passes it the form's "
        "values as an object of a form class. Fix: Give `fixture.admin.Tasks.archive` a form class as its first parameter, such "
        "as `form:Reschedule`, a `@:structInit final class` with a field for each value the form sends.",
        (TASKS, "archive()", "archive(form:ArchiveTask)"),
    ),
    "an action that takes a value": (
        (TASKS, "archive(form:ArchiveTask)", "archive(task:Int)"),
        SITE, 23, "Tasks.archive",
        "WPHX7386: `AdminPage.of` action `fixture.admin.Tasks.archive` takes `task:Int` first, but the page passes it the form's "
        "values as an object of a form class. Fix: Give `fixture.admin.Tasks.archive` a form class as its first parameter, such "
        "as `form:Reschedule`, a `@:structInit final class` with a field for each value the form sends.",
        (TASKS, "archive(task:Int)", "archive(form:ArchiveTask)"),
    ),
    "an action that returns text": (
        (TASKS, ARCHIVE + '\n\t\treturn {type: Info, message: ""};', "public static function archive(form:ArchiveTask):String {\n\t\treturn \"\";"),
        SITE, 23, "Tasks.archive",
        "WPHX7387: `AdminPage.of` action `fixture.admin.Tasks.archive` returns `String`, but the page shows its result as a "
        "notice. Fix: Change the return type of `fixture.admin.Tasks.archive` to `wordpresshx.ActionResult`.",
        (TASKS, 'archive(form:ArchiveTask):String {\n\t\treturn "";',
         'archive(form:ArchiveTask):wordpresshx.ActionResult {\n\t\treturn {type: Info, message: ""};'),
    ),
    "an action listed twice": (
        (SITE, ACTIONS, "actions: [Tasks.archive, Tasks.archive]"),
        SITE, 23, "Tasks.archive",
        "WPHX7388: The actions `fixture.admin.Tasks.archive` and `fixture.admin.Tasks.archive` both take the form class "
        "`fixture.admin.ArchiveTask`, and a form runs one action. Fix: Give `fixture.admin.Tasks.archive` a form class of its own.",
        (SITE, "actions: [Tasks.archive, Tasks.archive]", ACTIONS),
    ),
    # In another package, so Haxe has no problem with the two.
    "two form classes of one name": (
        (TASKS, "archive(form:ArchiveTask)", "archive(form:fixture.admin.other.Reschedule)"),
        SITE, 23, "Tasks.archive",
        "WPHX7392: The form classes `fixture.admin.Reschedule` and `fixture.admin.other.Reschedule` both give their action the "
        "name `hook-tracer-reschedule`, which comes from the class name. Fix: Rename the class "
        "`fixture.admin.other.Reschedule`, such as to `OtherReschedule`.",
        (TASKS, "other.Reschedule", "other.OtherReschedule"),
    ),
    "a page with the slug of a settings page": (
        (SITE, "[SettingsPage.of(ReviewSettings)]", "[SettingsPage.of(ReviewSettings), SettingsPage.of(fixture.admin.other.TaskPageSettings, {title: \"Task page\"})]"),
        SITE, 19, "TaskPage.render",
        "WPHX7383: The body function `fixture.markup.TaskPage.render` and the settings class "
        "`fixture.admin.other.TaskPageSettings` both give their page the slug `hook-tracer-task-page`, which comes from the "
        "class name. Fix: Move `fixture.markup.TaskPage.render` into a class of another name, such as `OtherTaskPage`.",
        (SITE, "AdminPage.of(TaskPage.render", "AdminPage.of(fixture.markup.OtherTaskPage.render"),
    ),
    "a post of a post type that is not declared": (
        (SITE, "\t\tpostTypes: [PostTypes.of(Task)],\n", ""),
        FORM, 7, "public final task:PostOf<Task>;",
        "WPHX7393: Form field `Reschedule.task` is a post of the class `fixture.admin.Task`, which `postTypes` of "
        "`WordPress.plugin` does not declare as a post type. Fix: Add `PostTypes.of(fixture.admin.Task)` to `postTypes`.",
        (SITE, "\t\tadminPages: [", "\t\tpostTypes: [PostTypes.of(fixture.admin.Task)],\n\t\tadminPages: ["),
    ),
    "a post type class instead of a post": (
        (FORM, "task:PostOf<Task>", "task:Task"),
        FORM, 7, "public final task:Task;",
        "WPHX7389: Form field `Reschedule.task` has type `fixture.admin.Task`, which a form cannot send. Fix: Declare the field "
        "as `public final task:wordpresshx.api.PostOf<fixture.admin.Task>;`.",
        (FORM, "public final task:Task;", "public final task:wordpresshx.api.PostOf<fixture.admin.Task>;"),
    ),
    "a post that can be null": (
        (FORM, "task:PostOf<Task>", "task:Null<PostOf<Task>>"),
        FORM, 7, "public final task:Null<PostOf<Task>>;",
        "WPHX7389: Form field `Reschedule.task` has type `Null<PostOf<fixture.admin.Task>>`, which a form "
        "cannot send. Fix: Declare the field as `public final task:wordpresshx.api.PostOf<fixture.admin.Task>;`.",
        (FORM, "public final task:Null<PostOf<Task>>;", "public final task:wordpresshx.api.PostOf<fixture.admin.Task>;"),
    ),
    "one of WordPress's own posts": (
        (FORM, "task:PostOf<Task>", "task:wordpresshx.api.Post"),
        FORM, 7, "public final task:wordpresshx.api.Post;",
        "WPHX7389: Form field `Reschedule.task` has type `Post`, which a form cannot send: a form names only posts of the "
        "plugin's own post types. It sends the ID of a WordPress post as a number, and the action itself must check that the "
        "user may edit that post. Fix: Declare the field as `public final task:Int;`.",
        (FORM, "public final task:wordpresshx.api.Post;", "public final task:Int;"),
    ),
    "a post of a type that is no class": (
        (FORM, "task:PostOf<Task>", "task:PostOf<TaskRow>"),
        FORM, 7, "public final task:PostOf<TaskRow>;",
        "WPHX7389: Form field `Reschedule.task` has type `PostOf<fixture.admin.TaskRow>`, which a form cannot send: `PostOf` takes a "
        "class that `postTypes` of `WordPress.plugin` declares. Fix: Declare the field as "
        "`public final task:wordpresshx.api.PostOf<fixture.admin.Task>;`.",
        (FORM, "public final task:PostOf<TaskRow>;", "public final task:wordpresshx.api.PostOf<fixture.admin.Task>;"),
    ),
    "an unknown capability of an action": (
        (SITE, "ManageOptions", "ManageTasks"),
        SITE, 23, "ManageTasks",
        # Haxe's own message.
        "Identifier 'ManageTasks' is not part of wordpresshx.Capability",
        (SITE, "ManageTasks", "PublishPosts"),
    ),
    "a capability of an action that every user has": (
        (SITE, "ManageOptions", 'Capability.custom("exist")'),
        SITE, 23, 'Capability.custom("exist")',
        "WPHX7382: The `capability` of an action of `AdminPage.of` is `exist`, which every user has. Fix: Name a capability that "
        "some users have and that is not about one object, such as `capability: EditOthersPosts`.",
        (SITE, 'Capability.custom("exist")', "EditOthersPosts"),
    ),
    "a capability of an action about one post": (
        (SITE, "ManageOptions", 'Capability.custom("edit_post")'),
        SITE, 23, 'Capability.custom("edit_post")',
        "WPHX7382: The `capability` of an action of `AdminPage.of` is `edit_post`, which is about one post, user or other object, "
        "and this check names none; a form field of the type `PostOf` has its post checked with `edit_post`. Fix: Name a "
        "capability that some users have and that is not about one object, such as `capability: EditOthersPosts`.",
        (SITE, 'Capability.custom("edit_post")', "EditOthersPosts"),
    ),
    "an action in braces without a capability": (
        (SITE, "{run: Tasks.archive, capability: ManageOptions}", "{run: Tasks.archive}"),
        SITE, 23, "{run: Tasks.archive}",
        "WPHX7394: The `actions` entry `{ run : Tasks.archive }` has no `capability`. Fix: Write the entry as `Tasks.archive`.",
        (SITE, "{run: Tasks.archive}", "Tasks.archive"),
    ),
    "a capability without an action": (
        (SITE, "{run: Tasks.archive, capability: ManageOptions}", "{capability: PublishPosts}"),
        SITE, 23, "{capability: PublishPosts}",
        "WPHX7394: The `actions` entry `{ capability : PublishPosts }` has no `run`. Fix: Write the entry as `{run: Tasks.archive, "
        "capability: PublishPosts}`.",
        (SITE, "{capability: PublishPosts}", "{run: Tasks.archive, capability: PublishPosts}"),
    ),
    "an unknown field of an action": (
        (SITE, "{run: Tasks.archive, capability:", "{run: Tasks.archive, capabilty:"),
        SITE, 23, "ManageOptions",
        "WPHX7007: An action of `AdminPage.of` has no option `capabilty`. Fix: Rename `capabilty` to `capability`, or remove it.",
        (SITE, "capabilty", "capability"),
    ),
    "a form class without fields": (
        (ARCHIVE_FORM, "\tpublic final task:PostOf<Task>;\n", ""),
        ARCHIVE_FORM, 6, "lines 6-7",
        "WPHX7054: Form class `fixture.admin.ArchiveTask` has no fields. Fix: Add a field to `fixture.admin.ArchiveTask`, such "
        "as `public final due:String;`.",
        (ARCHIVE_FORM, "ArchiveTask {\n", "ArchiveTask {\n\tpublic final due:String;\n"),
    ),
    "a form class with a method": (
        (ARCHIVE_FORM, "\tpublic final task:PostOf<Task>;\n", "\tpublic final task:PostOf<Task>;\n\tpublic function valid():Bool return task.id > 0;\n"),
        ARCHIVE_FORM, 8, "public function valid():Bool return task.id > 0",
        "WPHX7053: Form class `ArchiveTask` has the method `valid`, and a form class holds only the values that its form sends. "
        "Fix: Move `valid` to another class.",
        (ARCHIVE_FORM, "\tpublic function valid():Bool return task.id > 0;\n", ""),
    ),
    "a form field of another type": (
        (FORM, "notify:Bool", "notify:Float"),
        FORM, 10, "public final notify:Float;",
        "WPHX7389: Form field `Reschedule.notify` has type `Float`, which a form cannot send. Fix: Declare the field as "
        "`public final notify:String;`.",
        (FORM, "public final notify:Float;", "public final notify:String;"),
    ),
    "a form field that can be null": (
        (FORM, "dueDate:String", "dueDate:Null<String>"),
        FORM, 8, "public final dueDate:Null<String>;",
        "WPHX7389: Form field `Reschedule.dueDate` has type `Null<String>`, which a form cannot send. Fix: Declare the field as "
        "`public final dueDate:String;`.",
        (FORM, "public final dueDate:Null<String>;", "public final dueDate:String;"),
    ),
    "a form field with a default": (
        (FORM, "notify:Bool", "notify:Bool = true"),
        FORM, 10, "public final notify:Bool = true;",
        "WPHX7389: Form field `Reschedule.notify` has a default, but the form always sends the field. Fix: Declare the field as "
        "`public final notify:Bool;`.",
        (FORM, "public final notify:Bool = true;", "public final notify:Bool;"),
    ),
    "a form field that is not final": (
        (FORM, "public final notify", "public var notify"),
        FORM, 10, "public var notify:Bool;",
        "WPHX7389: Form field `Reschedule.notify` is not a `public final` field. Fix: Declare the field as "
        "`public final notify:Bool;`.",
        (FORM, "public var notify:Bool;", "public final notify:Bool;"),
    ),
    "a form field named action": (
        (FORM, "notify:Bool", "action:Bool"),
        FORM, 10, "public final action:Bool;",
        "WPHX7390: Form field `Reschedule.action` is named `action`, the name under which the form sends its action. Fix: Rename "
        "`action`, such as to `choice`.",
        (FORM, "action:Bool", "choice:Bool"),
    ),
    "a form field with an underscore": (
        (ARCHIVE_FORM, "task:PostOf<Task>", "task_id:PostOf<Task>"),
        ARCHIVE_FORM, 7, "public final task_id:PostOf<Task>;",
        "WPHX7390: Form field `ArchiveTask.task_id` is named `task_id`, which is not a lowercase letter and then letters and "
        "digits. Fix: Rename `task_id`, such as to `taskId`.",
        (ARCHIVE_FORM, "task_id", "taskId"),
    ),
}


# Classes that some mistakes and fixes name; no declaration of the positive fixture uses them.
FORM_SOURCE = "package fixture.admin.other;\n\n@:structInit final class {name} {{\n\tpublic final hours:Int;\n}}\n"
OTHER_SOURCES = {
    "src/fixture/admin/other/Reschedule.hx": FORM_SOURCE.format(name="Reschedule"),
    "src/fixture/admin/other/OtherReschedule.hx": FORM_SOURCE.format(name="OtherReschedule"),
    "src/fixture/admin/other/TaskPageSettings.hx": "package fixture.admin.other;\n\n@:structInit final class TaskPageSettings {\n"
    '\tpublic final owner = "";\n}\n',
    "src/fixture/markup/OtherTaskPage.hx": "package fixture.markup;\n\nimport fixture.admin.TaskRow;\n"
    "import wordpress.hx.hxx.ServerMarkup;\n\nfinal class OtherTaskPage {\n"
    "\tpublic static function render(tasks:Array<TaskRow>):ServerMarkup {\n\t\treturn <p>Tasks</p>;\n\t}\n}\n",
}


def edited(root: Path, edit: Edit) -> None:
    path, old, new = edit
    source = (root / path).read_text(encoding="utf-8")
    if source.count(old) != 1:
        raise SystemExit(f"{path} has {source.count(old)} times {old!r}")
    (root / path).write_text(source.replace(old, new), encoding="utf-8")


def check_mistake(scratch: Path, number: int, case: str) -> None:
    """The change of one case fails as written, in a folder of its own, and its fix compiles."""
    mistake, path, line, token, message, fix = MISTAKES[case]
    root = scratch / f"mistake-{number}"
    for directory in ("fixture/admin", "fixture/markup"):
        shutil.copytree(api.FIXTURES / "src" / directory, root / "src" / directory)
    for other, source in OTHER_SOURCES.items():
        (root / other).parent.mkdir(exist_ok=True)
        (root / other).write_text(source, encoding="utf-8")
    edited(root, mistake)
    result = api.compile_fixture("fixture.admin.Site", root / "plan.json", root=root)
    first = api.first_error(result)
    if result.returncode == 0 or first is None:
        raise SystemExit(f"{case}: a positioned error was expected:\n{result.stderr}")
    if first["first"] is not None:
        covered = f"lines {first['first']}-{first['last']}"
    else:
        covered = (root / first["path"]).read_text(encoding="utf-8").splitlines()[int(first["line"]) - 1]
        covered = covered[int(first["start"]) - 1 : int(first["end"]) - 1]
    actual = (first["path"], int(first["line"]), covered, first["message"])
    if actual != (path, line, token, message):
        raise SystemExit(f"{case}: unexpected error:\n  actual:   {actual}\n  expected: {(path, line, token, message)}")
    edited(root, fix)
    result = api.compile_fixture("fixture.admin.Site", root / "plan.json", root=root)
    if result.returncode != 0:
        raise SystemExit(f"{case}: the fix does not compile:\n{result.stderr}")


# A form of a class that no action takes, as the compile of the markup package types it.
UNKNOWN_ACTION_MESSAGE = (
    "WPHX7391: `AdminPage.action` names the class `fixture.admin.ArchiveTask`, which no function in the `actions` of an "
    "`AdminPage.of` takes. Fix: Add the function that takes `ArchiveTask` to the `actions` of an `AdminPage.of`."
)
OUTSIDE_MESSAGE = (
    "WPHX7703: `AdminPage.action` is called in `fixture.admin.Tasks`, outside the markup package `fixture.markup`, and only "
    "markup in that package writes the link it gives into HTML. Fix: Move this `AdminPage.action` call into a function of "
    "`fixture.markup`."
)


def check_form_action(scratch: Path) -> None:
    plan = "wordpress-hx-admin-actions=fixture.admin.Reschedule=hook-tracer-reschedule"
    arguments = [
        "fixture.markup.TaskPage", "-D", "reflaxe_php_profile=php74-modern-v1", "-D", "wordpress-hx-markup-lane=fixture.markup",
        "--macro", "wordpress.hx.hxx.ServerHxx.enable()",
        "--macro", "wordpresshx._internal.AdminPageMacros.formsInMarkup()", "--no-output",
    ]  # fmt: skip
    sources = api.FIXTURES / "src"
    complete = plan + ";fixture.admin.ArchiveTask=hook-tracer-archive-task"
    result = api.admin_url_haxe([*arguments, "-D", complete], sources)
    if result.returncode != 0:
        raise SystemExit(f"the forms of both actions should compile:\n{result.stderr}")
    first = api.first_error(api.admin_url_haxe([*arguments, "-D", plan], sources))
    if first is None or (int(first["line"]), first["message"]) != (22, UNKNOWN_ACTION_MESSAGE):
        raise SystemExit(f"unexpected error for a form of a class without an action: {first and first.group(0)}")
    root = scratch / "outside"
    for directory in ("fixture/admin", "fixture/markup"):
        shutil.copytree(api.FIXTURES / "src" / directory, root / "src" / directory)
    edited(root, (TASKS, '\t\treturn {type: Info, message: ""};', '\t\twordpresshx.WordPress.AdminPage.action(ArchiveTask);\n\t\treturn {type: Info, message: ""};'))
    first = api.first_error(api.compile_fixture("fixture.admin.Site", root / "plan.json", root=root))
    if first is None or (first["path"], int(first["line"]), first["message"]) != (TASKS, 16, OUTSIDE_MESSAGE):
        raise SystemExit(f"unexpected error for a form action outside the markup package: {first and first.group(0)}")


# Runs the generated methods (test/settings-adapter/expected/AdminPageAdapter.php.txt) against recording stand-ins for
# the WordPress functions they call. argv: the bridge file. wp_die() and check_admin_referer() end the request in
# WordPress; here they throw.
RUNNER = r"""<?php
declare(strict_types=1);

namespace {
    final class Stopped extends \Exception {}

    $GLOBALS['lacks'] = array();
    $GLOBALS['nonce'] = true;
    $GLOBALS['answer'] = array('type' => 'success', 'message' => 'Saved.');
    $GLOBALS['rows'] = array();
    $GLOBALS['stored'] = array();
    $GLOBALS['events'] = array();

    function current_user_can(string $capability, ?int $post = null): bool {
        $capability .= $post === null ? '' : ' ' . $post;
        $GLOBALS['events'][] = 'can ' . $capability;
        return !in_array($capability, $GLOBALS['lacks'], true);
    }
    function check_admin_referer(string $action): int {
        $GLOBALS['events'][] = 'nonce ' . $action;
        if (!$GLOBALS['nonce']) {
            throw new Stopped('expired');
        }
        return 1;
    }
    function wp_die(string $message, string $title, array $args): void {
        $GLOBALS['events'][] = 'die ' . $args['response'];
        throw new Stopped($message);
    }
    /** @param mixed $value @return mixed */
    function wp_unslash($value) {
        return is_array($value) ? array_map('wp_unslash', $value) : (is_string($value) ? stripslashes($value) : $value);
    }
    function get_current_user_id(): int {
        return 7;
    }
    /** @return mixed */
    function get_transient(string $name) {
        return $GLOBALS['stored'][$name] ?? false;
    }
    /** @param mixed $value */
    function set_transient(string $name, $value, int $seconds): bool {
        $GLOBALS['events'][] = 'keep ' . $seconds;
        $GLOBALS['stored'][$name] = $value;
        return true;
    }
    function delete_transient(string $name): bool {
        unset($GLOBALS['stored'][$name]);
        return true;
    }
    function admin_url(string $path): string {
        return 'https://example.test/wp-admin/' . $path;
    }
    function wp_safe_redirect(string $url): bool {
        $GLOBALS['events'][] = 'redirect ' . $url;
        return true;
    }
    function wp_admin_notice(string $message, array $args): void {
        echo '[' . $args['type'] . ($args['dismissible'] ? ' dismissible' : '') . ' role=' . $args['attributes']['role'] . ': ' . $message . ']';
    }
    function esc_html(string $text): string {
        return htmlspecialchars($text, ENT_QUOTES, 'UTF-8');
    }
    function esc_html__(string $text, string $domain): string {
        return esc_html($text);
    }
    function __(string $text, string $domain): string {
        return $text;
    }
    function get_admin_page_title(): string {
        return 'Tasks & more';
    }
    /** @param mixed $default @return mixed */
    function get_option(string $name, $default) {
        return 'ada';
    }
    function _doing_it_wrong(string $method, string $message, string $version): void {
        $GLOBALS['events'][] = 'report ' . $method;
    }
    function add_management_page(string $title, string $menu, string $capability, string $slug, callable $method): string {
        $GLOBALS['events'][] = array($title, $menu, $capability, $slug, $method[1]);
        return $slug;
    }
}

namespace Hidden {
    final class Array_hx {
        public $arr;

        public function __construct(array $items) {
            $this->arr = $items;
        }
    }
}

namespace Hidden\probe {
    final class SyncSettings {
        public $account;

        public function __construct($account) {
            $this->account = $account;
        }
    }

    final class Reschedule {
        public $values;

        public function __construct($task, $dueDate, $hours, $notify) {
            $this->values = array($task, $dueDate, $hours, $notify);
        }
    }

    final class ArchiveTask {
        public $task;

        public function __construct($task) {
            $this->task = $task;
        }
    }

    final class Tasks {
        public static function open() {
            return $GLOBALS['rows'] === null ? null : new \Hidden\Array_hx($GLOBALS['rows']);
        }

        public static function reschedule($form, $settings) {
            $GLOBALS['events'][] = array($form->values, $settings->account);
            return $GLOBALS['answer'] === null ? null : (object) $GLOBALS['answer'];
        }

        public static function archive($form) {
            $GLOBALS['events'][] = array('archive', $form->task);
            return (object) $GLOBALS['answer'];
        }
    }
}

namespace Hidden\wordpresshx\privateentry {
    // Posts.find for the post type probe_plugin_task: 12 is its only post.
    final class FormPosts {
        public static function post_probe_plugin_task($id) {
            $GLOBALS['events'][] = 'find ' . $id;
            return $id === 12 ? (object) array('id' => 12, 'title' => 'One') : null;
        }
    }
}

namespace Acme\Probe\Markup {
    final class TaskPage {
        public static function render(array $tasks): string {
            return '<p>' . json_encode($tasks) . '</p>';
        }
    }

    final class SyncState {
        public static function render(array $settings): string {
            return '<p>' . $settings['account'] . '</p>';
        }
    }
}

namespace {
    require $argv[1];

    use Acme\Probe\PrivateBridge;

    /** What `$call` did, and what it printed. */
    function record(callable $call): array {
        $GLOBALS['events'] = array();
        ob_start();
        try {
            $call();
        } catch (Stopped $stopped) {
            $GLOBALS['events'][] = 'stopped';
        }
        return array('events' => $GLOBALS['events'], 'printed' => ob_get_clean());
    }

    function send(array $values, string $method = 'POST', string $action = 'reschedule'): array {
        $_POST = array_map(static function ($value) {
            return is_string($value) ? addslashes($value) : $value;
        }, $values);
        $_SERVER['REQUEST_METHOD'] = $method;
        return record(array(PrivateBridge::class, 'admin_action_probe_plugin_' . $action));
    }

    $page = array(PrivateBridge::class, 'admin_page_probe_plugin_task_page');
    $right = array('task' => '12', 'dueDate' => 'O\'Brien "x" \\', 'hours' => '-2147483648', 'notify' => '1');
    $result = array('menu' => record(array(PrivateBridge::class, 'register_admin_pages'))['events']);
    $GLOBALS['rows'] = array((object) array('id' => 1, 'title' => 'One', 'secret' => 'x'));
    $result['page'] = record($page);
    $result['settingsPage'] = record(array(PrivateBridge::class, 'admin_page_probe_plugin_sync_state'));
    $GLOBALS['rows'] = array((object) array('id' => '1', 'title' => 'One'));
    $result['mistypedRow'] = record($page);
    $GLOBALS['rows'] = null;
    $result['noArray'] = record($page);
    $GLOBALS['rows'] = array();

    $GLOBALS['answer'] = array('type' => 'error', 'message' => '<b>No</b>');
    $result['sent'] = send($right);
    $result['shown'] = array(record($page)['printed'], record($page)['printed']);
    $GLOBALS['answer'] = array('type' => 'info', 'message' => '');
    $result['emptyMessage'] = send(array('task' => '12', 'dueDate' => '', 'hours' => '0'));
    $GLOBALS['answer'] = array('type' => 'critical', 'message' => 'x');
    $result['unknownType'] = send($right);
    $result['roles'] = array();
    foreach (array('success', 'info', 'warning') as $type) {
        $GLOBALS['answer'] = array('type' => $type, 'message' => 'x');
        send($right);
        $result['roles'][] = record($page)['printed'];
    }
    $GLOBALS['answer'] = null;
    $result['nullAnswer'] = send($right);
    $GLOBALS['answer'] = array('type' => 'success', 'message' => 'Saved.');

    $result['refused'] = array();
    foreach (array(
        'noTask' => array('task' => null),
        'noDate' => array('dueDate' => null),
        'noHours' => array('hours' => null),
        'dateArray' => array('dueDate' => array('x')),
        'dateBytes' => array('dueDate' => "\xff"),
        'taskEmpty' => array('task' => ''),
        'taskZero' => array('task' => '012'),
        'taskSpace' => array('task' => ' 12'),
        'taskExponent' => array('task' => '12e0'),
        'taskWide' => array('task' => '2147483648'),
        'taskHuge' => array('task' => '99999999999999999999'),
        'taskArray' => array('task' => array('12')),
        'hoursZero' => array('hours' => '01'),
        'notifyOn' => array('notify' => 'on'),
        'notifyEmpty' => array('notify' => ''),
    ) as $name => $change) {
        $result['refused'][$name] = implode(', ', send(array_merge($right, $change))['events']);
    }
    $result['refused']['link'] = implode(', ', send($right, 'GET')['events']);
    // The post: one that Posts.find does not give, and one that the user may not edit. 0 and -1 are no IDs.
    $result['otherPosts'] = array();
    foreach (array('13', '0', '-1') as $task) {
        $result['otherPosts'][$task] = implode(', ', send(array_merge($right, array('task' => $task)))['events']);
    }
    $GLOBALS['lacks'] = array('edit_post 12');
    $result['notEditable'] = send($right);
    // An action with a capability of its own needs the page's too.
    $GLOBALS['lacks'] = array();
    $result['archived'] = send(array('task' => '12'), 'POST', 'archive_task');
    $GLOBALS['lacks'] = array('delete_others_posts');
    $result['notArchiver'] = send(array('task' => '12'), 'POST', 'archive_task');
    $GLOBALS['lacks'] = array('edit_others_posts');
    $result['archiverWithoutPage'] = send(array('task' => '12'), 'POST', 'archive_task');
    $result['notAllowed'] = array(record($page), send($right));
    $GLOBALS['nonce'] = false;
    $result['badNonce'] = send($right);
    $GLOBALS['lacks'] = array();
    // A value of another shape that other code stored under the same name shows nothing.
    $GLOBALS['stored'] = array('wphx_result_4af2c53f8ab9e7dd2af272358c7cf041_7' => array('type' => 'error'));
    $result['otherStored'] = record($page)['printed'];
    echo json_encode($result, JSON_UNESCAPED_SLASHES);
}
"""

HEADING = '<div class="wrap"><h1>Tasks &amp; more</h1>'
CHECKED = ["nonce probe-plugin-reschedule", "can edit_others_posts"]
ARCHIVE_CHECKED = ["nonce probe-plugin-archive-task", "can edit_others_posts"]
REDIRECT = "redirect https://example.test/wp-admin/tools.php?page=probe-plugin-task-page"
REPORT = "report Acme\\Probe\\PrivateBridge::"
TASK = {"id": 12, "title": "One"}
# The post is read only for a user who may edit it.
FOUND = ["can edit_post 12", "find 12"]
RIGHT = [[TASK, 'O\'Brien "x" \\', -2147483648, True], "ada"]
# Written by hand.
BEHAVIOR: dict[str, object] = {
    "menu": [
        ["Task review", "Task review", "edit_others_posts", "probe-plugin-task-page", "admin_page_probe_plugin_task_page"],
        ["Sync state", "Sync state", "manage_options", "probe-plugin-sync-state", "admin_page_probe_plugin_sync_state"],
    ],
    # Only the declared fields of the record reach the markup.
    "page": {"events": ["can edit_others_posts"], "printed": HEADING + '<p>[{"id":1,"title":"One"}]</p></div>'},
    "settingsPage": {"events": ["can manage_options"], "printed": HEADING + "<p>ada</p></div>"},
    "mistypedRow": {"events": ["can edit_others_posts", REPORT + "admin_page_probe_plugin_task_page"], "printed": HEADING + "</div>"},
    "noArray": {"events": ["can edit_others_posts", REPORT + "admin_page_probe_plugin_task_page"], "printed": HEADING + "</div>"},
    "sent": {"events": [*CHECKED, *FOUND, RIGHT, "keep 60", REDIRECT], "printed": ""},
    # Shown once, escaped.
    "shown": [HEADING + "[error dismissible role=alert: &lt;b&gt;No&lt;/b&gt;]<p>[]</p></div>", HEADING + "<p>[]</p></div>"],
    # A screen reader stops what it reads for an alert, and announces a status when it pauses.
    "roles": [
        HEADING + f"[{answer} dismissible role={role}: x]<p>[]</p></div>"
        for answer, role in (("success", "status"), ("info", "status"), ("warning", "alert"))
    ],
    "emptyMessage": {"events": [*CHECKED, *FOUND, [[TASK, "", 0, False], "ada"], REDIRECT], "printed": ""},
    "unknownType": {"events": [*CHECKED, *FOUND, RIGHT, REPORT + "admin_action_probe_plugin_reschedule", REDIRECT], "printed": ""},
    "nullAnswer": {"events": [*CHECKED, *FOUND, RIGHT, REPORT + "admin_action_probe_plugin_reschedule", REDIRECT], "printed": ""},
    # The Haxe function never runs.
    "refused": dict.fromkeys(
        (
            "noTask", "noDate", "noHours", "dateArray", "dateBytes", "taskEmpty", "taskZero", "taskSpace", "taskExponent",
            "taskWide", "taskHuge", "taskArray", "hoursZero", "notifyOn", "notifyEmpty", "link",
        ),
        ", ".join([*CHECKED, "die 400", "stopped"]),
    ),  # fmt: skip
    "otherPosts": {task: ", ".join([*CHECKED, f"can edit_post {task}", f"find {task}", "die 403", "stopped"]) for task in ("13", "0", "-1")},
    "notEditable": {"events": [*CHECKED, "can edit_post 12", "die 403", "stopped"], "printed": ""},
    "archived": {"events": [*ARCHIVE_CHECKED, "can delete_others_posts", *FOUND, ["archive", TASK], "keep 60", REDIRECT], "printed": ""},
    "notArchiver": {"events": [*ARCHIVE_CHECKED, "can delete_others_posts", "die 403", "stopped"], "printed": ""},
    "archiverWithoutPage": {"events": [*ARCHIVE_CHECKED, "die 403", "stopped"], "printed": ""},
    "notAllowed": [
        {"events": ["can edit_others_posts"], "printed": ""},
        {"events": [*CHECKED, "die 403", "stopped"], "printed": ""},
    ],
    # The nonce comes first.
    "badNonce": {"events": ["nonce probe-plugin-reschedule", "stopped"], "printed": ""},
    "otherStored": HEADING + "<p>[]</p></div>",
}


def check_adapter(scratch: Path) -> None:
    printed = subprocess.run(
        [
            "haxe",
            *("-cp", str(api.PACKAGE / "src")),
            *api.API_PATHS,
            *("-cp", str(api.REPOSITORY / "compiler/reflaxe.php/src")),
            *("-cp", str(api.REPOSITORY / "compiler/wordpress/src")),
            *("-cp", str(api.REPOSITORY / "packages/hxx/src")),
            *("-cp", str(api.PACKAGE / "test/settings-adapter/src")),
            *("-main", "settingsadapter.PrintAdminPages"),
            "--interp",
        ],
        text=True,
        capture_output=True,
        check=False,
    )
    expected = (api.PACKAGE / "test/settings-adapter/expected/AdminPageAdapter.php.txt").read_text(encoding="utf-8")
    if printed.returncode != 0 or printed.stdout != expected:
        raise SystemExit(f"generated admin page methods differ from the reviewed PHP:\n{printed.stdout}{printed.stderr}")
    bridge, separator, _registrations = printed.stdout.partition("}\n<?php")
    if not separator:
        raise SystemExit("admin page output has no registration file")
    adapters = scratch / "adapters"
    adapters.mkdir()
    (adapters / "PrivateBridge.php").write_text(bridge + "}\n", encoding="utf-8")
    (adapters / "run.php").write_text(RUNNER, encoding="utf-8")
    api.check_php_runs(adapters, ["run.php", "PrivateBridge.php"], BEHAVIOR, "generated admin page methods")


def main() -> None:
    with tempfile.TemporaryDirectory(prefix="wordpresshx-admin-pages-") as raw:
        scratch = Path(raw)
        mistakes = [lambda number=number, case=case: check_mistake(scratch, number, case) for number, case in enumerate(MISTAKES)]
        run_checks([*mistakes, lambda: check_form_action(scratch), lambda: check_adapter(scratch)])
    print(f"admin pages passed: {len(mistakes)} compile errors whose fix compiles, 2 refused form actions, the generated methods run")


if __name__ == "__main__":
    main()
