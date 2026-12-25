#!/usr/bin/env python3
"""Check the generated core hook contracts against WordPress 7.0 at run time.

1. Type recorder. A fresh WordPress 7.0 site gets type-recorder.php as a
   must-use plugin, with every CoreHooks contract (printed by
   packages/cli/test/project-api/src/contracts/PrintCoreContracts.hx). The
   recorder adds a callback to each contract's hook that notes the PHP type of
   each argument, at the earliest priority, at 10 and at 100.
   type-driver.php then drives core as an administrator: posts, revisions,
   meta, terms, comments, users, options, an attachment and the Attach
   action, a menu, links, cron, REST, a sign-on, admin Ajax handlers, archives,
   the calendar and an author box. Over HTTP, a visitor reads
   front-end pages and feeds, and an administrator logs in and opens the
   admin screens. The check fails when any contract received a missing
   argument or one of another type than it declares, by the adapter's rule
   (a canonical decimal string is an Int). Multisite paths are not driven;
   their contracts rest on the docblocks and the override list. Two
   hand-written lists of hooks must each have been called: central ones, and
   those whose override entries the recorder made unnecessary.

2. Plugin. The wphx entry given as the first argument
   (packages/cli/build/wphx.js) builds the plugin typed-core, whose Haxe
   callbacks are registered on CoreHooks.theContent, savePost, excerptLength,
   commentsOpen, theTitle (the reviewed alias), gettext, wpTriggerErrorRun
   and addedTermRelationship, and on the plugin's own contract for
   add_term_relationship. Core passes the term taxonomy ID of both term hooks
   as a numeric string, which their Int argument accepts. A callback on
   CoreHooks.transitionPostStatus takes the WP_Post as a HookPost, and one on
   the action form-plugin/entry.saved of another plugin, whose name has a
   slash, a dash and a dot, takes one too. The plugin's admin page shows the
   title and content of the post, whose script must arrive as text. A callback on
   CoreHooks.postTypeLink changes the public address of a task and reads that
   task while WordPress makes the address, and a post whose texts WordPress
   escaped for a form arrives with the stored title.
   The published plugin must carry no CoreHooks class. It is installed with
   WordPress's upload installer and activated, and core-hooks-wordpress.php
   runs WordPress's own wp_insert_post(), the_content(), wp_trim_excerpt(),
   comments_open(), get_the_title(), wp_publish_post() and wp_trash_post().
   The only _doing_it_wrong() report is the one for an object that is no
   WP_Post.

3. Report re-entrancy. With WP_DEBUG on, _doing_it_wrong() translates its
   message (gettext) and calls wp_trigger_error() (wp_trigger_error_run).
   core-hooks-wordpress.php debug lets another plugin's gettext filter return
   null and fires wp_trigger_error_run with a number as the function name.
   Each mismatch must be reported exactly once and the request must end; the
   matching wp_trigger_error_run calls inside the reports reach the callback.

Each expected value is written by hand from the plugin source and WordPress
7.0 behavior, named next to it.
"""

from __future__ import annotations

import hashlib
import json
import subprocess
import sys
import tempfile
import time
import zipfile
from importlib import import_module
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "scripts/scaffold"))
sys.path.insert(0, str(ROOT / "scripts/examples"))

plugin_production = import_module("test-plugin-production")
first_vertical = import_module("test-first-vertical")

SLUG = "typed-core"
PLUGIN = f"{SLUG}/{SLUG}.php"
BOOTSTRAP = "Typed\\Core\\Bootstrap"
BRIDGE = "Typed\\Core\\PrivateBridge"
SERVICE = first_vertical.SERVICE
RECORD = "/tmp/wordpresshx-type-record.jsonl"
MU_PLUGIN = "/var/www/html/wp-content/mu-plugins/wordpresshx-type-recorder.php"

SITE_SOURCE = """package typed.core;

import typed.core.markup.LastPost;
import wordpresshx.CoreHooks;
import wordpresshx.WordPress;

final class Site {
\tpublic static final definition = WordPress.plugin({
\t\tpostTypes: [PostTypes.of(Task)],
\t\tadminPages: [AdminPage.of(LastPost.render, {title: "Last post", capability: ManageOptions, load: Posted.last})],
\t\thooks: [
\t\t\tHook.filter(CoreHooks.theContent, Pages.addFooter),
\t\t\tHook.action(CoreHooks.savePost, Pages.rememberSave, Priority.Late),
\t\t\tHook.filter(CoreHooks.excerptLength, Pages.shorterExcerpt),
\t\t\tHook.filter(CoreHooks.commentsOpen, Pages.closeComments),
\t\t\tHook.filter(CoreHooks.theTitle, Pages.markTitle),
\t\t\tHook.filter(CoreHooks.gettext, Pages.keepTranslation),
\t\t\tHook.action(CoreHooks.wpTriggerErrorRun, Pages.countError),
\t\t\tHook.action(Pages.relationship, Pages.rememberTerm),
\t\t\tHook.action(CoreHooks.addedTermRelationship, Pages.rememberAddedTerm),
\t\t\tHook.action(CoreHooks.transitionPostStatus, Posted.onStatus),
\t\t\tHook.filter(CoreHooks.postTypeLink, Posted.address),
\t\t\tHook.action(Posted.formSaved, Posted.onForm)
\t\t]
\t});
}
"""

PAGES_SOURCE = """package typed.core;

import wordpresshx.WordPress;

final class Pages {
\t/** The plugin's own contract for a core hook, in place of the generated one. */
\tpublic static final relationship:ActionHook<(objectId:Int, ttId:Int) -> Void> = Hook.declareAction("add_term_relationship");

\tstatic var lastSaved = 0;
\tstatic var errors = 0;
\tstatic var lastTerm = 0;
\tstatic var addedTerm = "";

\tpublic static function addFooter(content:String):String {
\t\treturn content + "<p>Last saved post: " + lastSaved + ", errors: " + errors + ", term: " + lastTerm + ", added: " + addedTerm + "</p>";
\t}

\tpublic static function rememberTerm(objectId:Int, ttId:Int):Void {
\t\tlastTerm = ttId;
\t}

\tpublic static function rememberAddedTerm(objectId:Int, ttId:Int, taxonomy:String):Void {
\t\taddedTerm = taxonomy + " " + ttId;
\t}

\tpublic static function rememberSave(postId:Int):Void {
\t\tlastSaved = postId;
\t}

\tpublic static function shorterExcerpt(length:Int):Int {
\t\treturn Std.int(length / 11);
\t}

\tpublic static function closeComments(open:Bool, postId:Int):Bool {
\t\treturn open && postId != lastSaved;
\t}

\tpublic static function markTitle(title:String, postId:Int):String {
\t\treturn title + " #" + postId;
\t}

\tpublic static function keepTranslation(translation:String, text:String, domain:String):String {
\t\treturn translation;
\t}

\tpublic static function countError(functionName:String, message:String, errorLevel:Int):Void {
\t\terrors++;
\t}
}
"""

TASK_SOURCE = """package typed.core;

/** A task, with its post meta. */
@:structInit final class Task {
\tpublic final due = "someday";
}
"""

# The texts of the post that a hook passed last, which the page shows.
SEEN_SOURCE = """package typed.core;

typedef Seen = {
\tfinal title:String;
\tfinal content:String;
\tfinal taskTitle:String;
}
"""

POSTED_SOURCE = """package typed.core;

import wordpresshx.WordPress;
import wordpresshx.api.HookPost;
import wordpresshx.api.Posts;

/** The posts that WordPress and another plugin pass. */
final class Posted {
\t/** The action of a form plugin, with a slash in its name. */
\tpublic static final formSaved:ActionHook<(form:String, post:HookPost) -> Void> = Hook.declareAction("form-plugin/entry.saved");

\t/** What this plugin says of each post, for the probe. */
\tpublic static final changed:ActionHook<(line:String) -> Void> = Hook.declareAction("typed_core_changed");

\tstatic var seen:Seen = {title: "", content: "", taskTitle: ""};

\tpublic static function onStatus(newStatus:String, oldStatus:String, post:HookPost):Void {
\t\tfinal task = post.as(Task);
\t\tseen = {title: post.title, content: post.content, taskTitle: task == null ? "no task" : task.title};
\t\tif (task != null) {
\t\t\tfinal stored = Posts.findWithoutPermissionCheck(Task, post.id);
\t\t\tchanged.fire(oldStatus + " to " + newStatus + ": " + task.title + ", due " + task.meta.due + ", stored "
\t\t\t\t+ (stored == null ? "nothing" : stored.title));
\t\t} else {
\t\t\tchanged.fire(oldStatus + " to " + newStatus + ": " + post.typeName + " " + post.id + " is " + post.statusName);
\t\t}
\t}

\tpublic static function onForm(form:String, post:HookPost):Void {
\t\tfinal task = post.as(Task);
\t\tchanged.fire(form + " for " + post.typeName + " " + post.id + ", " + post.title + (task == null ? "" : ", at " + task.link));
\t}

\t/** Reads the post whose address WordPress is making, in both ways, each of which asks for its address. */
\tpublic static function address(url:String, post:HookPost):String {
\t\tfinal task = post.as(Task);
\t\tfinal stored = task == null ? null : Posts.findWithoutPermissionCheck(Task, task.id);
\t\treturn stored == null ? url : url + "#" + stored.meta.due;
\t}

\tpublic static function last():Seen {
\t\treturn seen;
\t}
}
"""

LAST_POST_SOURCE = """package typed.core.markup;

import typed.core.Seen;
import wordpress.hx.hxx.ServerMarkup;

/** Tools > Last post. */
final class LastPost {
\tpublic static function render(seen:Seen):ServerMarkup {
\t\treturn <p title={seen.title}>{seen.title}|{seen.content}|{seen.taskTitle}</p>;
\t}
}
"""

TASK_TITLE = 'Fix <script>alert(1)</script> & "go"'
TASK_TITLE_HTML = "Fix &lt;script&gt;alert(1)&lt;/script&gt; &amp; &quot;go&quot;"
WORDS = "One two three four five six seven eight nine ten eleven twelve"

# Front-end requests of a visitor; {post}, {page} and {category} come from the driver.
VISITOR_PAGES = (
    "/",
    "/?p={post}",
    "/?page_id={page}",
    "/?cat={category}",
    "/?author=1",
    "/?s=typed",
    "/?p=999999",
    "/?feed=rss2",
    "/?feed=comments-rss2",
    "/?feed=comments-atom",
    "/?rest_route=/wp/v2/posts",
    "/wp-login.php",
)

# Admin screens an administrator opens after logging in through wp-login.php.
# The menu and widget screens are left out: the default block theme has
# neither, and WordPress answers them with wp_die().
ADMIN_SCREENS = (
    "/wp-admin/",
    "/wp-admin/edit.php",
    "/wp-admin/edit.php?post_type=page",
    "/wp-admin/edit.php?post_status=trash&post_type=post",
    "/wp-admin/post-new.php",
    "/wp-admin/post.php?post={post}&action=edit",
    "/wp-admin/edit-tags.php?taxonomy=category",
    "/wp-admin/term.php?taxonomy=category&tag_ID={category}",
    "/wp-admin/edit-tags.php?taxonomy=post_tag",
    "/wp-admin/edit-comments.php",
    "/wp-admin/comment.php?action=editcomment&c={comment}",
    "/wp-admin/users.php",
    "/wp-admin/user-new.php",
    "/wp-admin/profile.php",
    "/wp-admin/upload.php",
    "/wp-admin/media-new.php",
    "/wp-admin/themes.php",
    "/wp-admin/plugins.php",
    "/wp-admin/tools.php",
    "/wp-admin/export.php",
    "/wp-admin/site-health.php",
    "/wp-admin/options-general.php",
    "/wp-admin/options-writing.php",
    "/wp-admin/options-reading.php",
    "/wp-admin/options-discussion.php",
    "/wp-admin/options-media.php",
    "/wp-admin/options-permalink.php",
    "/wp-admin/options-privacy.php",
    "/wp-admin/update-core.php",
    "/wp-admin/site-editor.php",
)


# Hand-written: hooks the recorder must see called, so the check cannot stay
# green after the driver stops reaching core. The five hooks the plugin below
# uses, and central ones of the front end, the admin and the archives.
REQUIRED_HOOKS = (
    "the_content",
    "save_post",
    "excerpt_length",
    "comments_open",
    "the_title",
    "wp_insert_post",
    "wp_head",
    "init",
    "admin_init",
    "month_link",
    "transition_post_status",
)

# Hand-written: hooks whose override entries were removed because the
# recorder saw core pass only what their contracts accept, with a decimal
# string for an Int (wordpresshx-khj.1.48). The recorder must keep calling
# them, or that evidence is gone.
WIDENED_HOOKS = (
    "add_term_relationship",
    "added_term_relationship",
    "clean_comment_cache",
    "comment_atom_entry",
    "commentrss2_item",
    "delete_link",
    "delete_term",
    "delete_term_taxonomy",
    "deleted_link",
    "deleted_term_taxonomy",
    "get_usernumposts",
    "pre_user_id",
    "spam_comment",
    "spammed_comment",
    "update_postmeta",
    "update_term_count",
    "updated_postmeta",
    "wp_edit_nav_menu_walker",
    "wp_media_attach_action",
    "wp_update_term_parent",
    "year_link",
)

CHECKED_TYPES = ("String", "Int", "Bool", "HookPost")


def core_contracts() -> dict[str, dict[str, object]]:
    """Every CoreHooks contract, as PrintCoreContracts prints it after the registration checks."""
    fixtures = ROOT / "packages/cli/test/project-api"
    result = subprocess.run(
        ["haxe", "-cp", str(ROOT / "packages/cli/project-api"), "-cp", str(ROOT / "packages/build/src"), "-cp", "src", "-main", "contracts.PrintCoreContracts", "--interp"],
        cwd=fixtures,
        text=True,
        capture_output=True,
        check=True,
    )
    contracts: dict[str, dict[str, object]] = {}
    for row in result.stdout.splitlines():
        field, hook, kind, rest = row.split(" ", 3)
        arguments = rest[1 : rest.index(") ")]
        types = [argument.split(":", 1)[1] for argument in arguments.split(", ")] if arguments else []
        contracts[hook] = {"field": field, "kind": kind, "types": types}
    return contracts


def record_types(site: object, contracts: dict[str, dict[str, object]], scratch: Path) -> dict[str, object]:
    table = scratch / "core-contracts.json"
    table.write_text(json.dumps(contracts))
    site.copy(table, "/opt/wordpresshx/core-contracts.json")
    site.copy(ROOT / "scripts/wordpress-hooks/type-driver.php", "/opt/wordpresshx/type-driver.php")
    site.copy(ROOT / "scripts/wordpress-hooks/type-matches.php", "/opt/wordpresshx/type-matches.php")
    site.copy(ROOT / "scripts/examples/first-vertical-wordpress.php", "/opt/wordpresshx/first-vertical-wordpress.php")
    site.run("exec", "--no-TTY", SERVICE, "mkdir", "-p", "/var/www/html/wp-content/mu-plugins")
    site.copy(ROOT / "scripts/wordpress-hooks/type-recorder.php", MU_PLUGIN)
    started = time.monotonic()
    # The site answers as http://wordpress-mariadb, the host name of the HTTP sessions.
    _, prepared = site.php("/opt/wordpresshx/first-vertical-wordpress.php", "prepare", *first_vertical.SUBSCRIBER, user="www-data")
    assert prepared.get("home") == "http://wordpress-mariadb", prepared
    _, driven = site.php("/opt/wordpresshx/type-driver.php", user="www-data")
    assert all(outcome == "ok" for outcome in driven["steps"].values()), driven
    # wp_allow_comment() refuses the same comment twice.
    assert driven["duplicate"] == "comment_duplicate", driven
    ids = {name: driven[name] for name in ("post", "page", "category", "comment")}
    port = site.port()
    visitor, admin = first_vertical.Session(port, site.php_version), first_vertical.Session(port, site.php_version)
    admin.log_in(first_vertical.ADMIN)
    statuses = {}
    for session, paths in ((visitor, VISITOR_PAGES), (admin, ADMIN_SCREENS)):
        for path in paths:
            target = path.format(**ids)
            status, _, _ = session.request("GET", target)
            statuses[target] = status
    errors = {target: status for target, status in statuses.items() if status >= 500}
    assert not errors, errors
    site.run("exec", "--no-TTY", SERVICE, "rm", "-f", MU_PLUGIN)
    calls: dict[str, int] = {}
    mismatches: dict[tuple[str, int, str, str], str] = {}
    requests = 0
    for line in site.run("exec", "--no-TTY", SERVICE, "cat", RECORD).splitlines():
        record = json.loads(line)
        requests += 1
        for hook, entry in record["hooks"].items():
            calls[hook] = calls.get(hook, 0) + entry.get("calls", 0)
            for key, where in (entry.get("mismatches") or {}).items():
                position, stage, observed = key.split("\t")
                # One line per hook, argument and PHP type, with its first value and call site.
                kind = observed.split("(", 1)[0]
                mismatches.setdefault((hook, int(position), kind), f"{observed} ({stage}) at {where}")
    if mismatches:
        lines = []
        for (hook, position, _), example in sorted(mismatches.items()):
            contract = contracts[hook]
            lines.append(f"{hook}: CoreHooks.{contract['field']} argument {position + 1} is {contract['types'][position]}, but got {example}")
        raise AssertionError("generated contracts received other types in WordPress 7.0:\n" + "\n".join(lines))
    missing = [hook for hook in REQUIRED_HOOKS + WIDENED_HOOKS if calls.get(hook, 0) == 0]
    assert not missing, f"the recorder saw no call of {missing}"
    typed = [hook for hook, contract in contracts.items() if any(kind in CHECKED_TYPES for kind in contract["types"])]
    exercised = [hook for hook in typed if calls.get(hook, 0) > 0]
    return {
        "requests": requests,
        "contracts": len(contracts),
        "typedContracts": len(typed),
        "exercisedTypedContracts": len(exercised),
        "checkedArguments": sum(len([kind for kind in contracts[hook]["types"] if kind in CHECKED_TYPES]) for hook in exercised),
        "hookCalls": sum(calls.values()),
        "mismatches": 0,
        "seconds": round(time.monotonic() - started),
    }


def expected_probe(first: int, second: int, task: int, escaped: int, plain: str) -> dict[str, object]:
    return {
        # add_filter/add_action with accepted_args equal to the hook arguments
        # each callback takes; Priority.Late is 100.
        "registrations": {
            "the_content": {"priority": 10, "acceptedArgs": 1},
            "save_post": {"priority": 100, "acceptedArgs": 1},
            "excerpt_length": {"priority": 10, "acceptedArgs": 1},
            "comments_open": {"priority": 10, "acceptedArgs": 2},
            "the_title": {"priority": 10, "acceptedArgs": 2},
            "gettext": {"priority": 10, "acceptedArgs": 3},
            "wp_trigger_error_run": {"priority": 10, "acceptedArgs": 3},
            "add_term_relationship": {"priority": 10, "acceptedArgs": 2},
            "added_term_relationship": {"priority": 10, "acceptedArgs": 3},
            "transition_post_status": {"priority": 10, "acceptedArgs": 3},
            "post_type_link": {"priority": 10, "acceptedArgs": 2},
            "form-plugin/entry.saved": {"priority": 10, "acceptedArgs": 2},
        },
        "first": first,
        "second": second,
        "task": task,
        "escaped": escaped,
        # get_post( $id, OBJECT, 'edit' ) escapes the title for a form; the callback gets the stored one, in "changes".
        "editTitle": "AT&amp;T &lt;b&gt;",
        # The filter of the plugin adds the due date once, and the plain address is the one without the filter.
        "plain": plain,
        "address": f"{plain}#Friday",
        # the_content(): wpautop (priority 10, registered by core before the
        # plugin) wraps the text in <p>, then the callback appends the ID that
        # save_post last passed, the first post's, as wp_insert_post() fires it.
        # WP_DEBUG is off, so wp_trigger_error_run never ran. wp_insert_post()
        # put the post in Uncategorized, whose term taxonomy ID
        # add_term_relationship and added_term_relationship passed as the
        # string '1' (from term_exists()); both callbacks got the Int 1.
        "content": f"<p>{WORDS}</p>\n<p>Last saved post: {first}, errors: 0, term: 1, added: category 1</p>",
        # wp_trim_excerpt(): excerpt_length passes the default 55, the callback
        # returns 55 / 11 = 5, and wp_trim_words() keeps five words and adds
        # the default excerpt_more, " [&hellip;]".
        "excerpt": "One two three four five [&hellip;]",
        # get_the_title(): the reviewed the_title passes the title and the post ID.
        "title": f"Core hooks #{first}",
        # comments_open(): both posts are open; the callback closes the one
        # whose ID save_post passed last, the second.
        "firstOpen": True,
        "secondOpen": False,
        # Each status change, as wp_transition_post_status() passes it. The meta is what is stored when the callback asks for it:
        # nothing at the first save, so the default. The texts are the ones passed, also when the stored post has others.
        "changes": [
            f"new to publish: post {first} is publish",
            f"new to publish: post {second} is publish",
            f"new to draft: {TASK_TITLE}, due someday, stored {TASK_TITLE}",
            f"draft to publish: {TASK_TITLE}, due Friday, stored {TASK_TITLE}",
            f"draft to publish: Only passed, due Friday, stored {TASK_TITLE}",
            f"new to publish: post {escaped} is publish",
            f"edit for post {escaped}, AT&T <b>",
            f"link for typed_core_task {task}, {TASK_TITLE}, at {plain}#Friday",
            # The trash is outside PostStatus, so the post is no PostOf<Task>.
            f"publish to trash: typed_core_task {task} is trash",
            f"contact for post {first}, Core hooks",
        ],
        # The browser gets no <script>: every text of the post is escaped, also the title of the PostOf<Task>.
        "page": '<div class="wrap"><h1>Last post</h1>'
        f'<p title="{TASK_TITLE_HTML}">{TASK_TITLE_HTML}|&lt;script&gt;alert(2)&lt;/script&gt;|{TASK_TITLE_HTML}</p></div>',
        # The object that is no WP_Post, once.
        "reports": [f"{BRIDGE}::onForm"],
    }


# Hand-written from _doing_it_wrong() and wp_trigger_error() in WordPress 7.0
# and the adapter's guard: one report per mismatch, named after the adapter
# method; the reports' own mismatched gettext calls are skipped silently.
EXPECTED_DEBUG = {
    # The other plugin's gettext filter returned null, so the adapter skipped
    # keepTranslation and returned its first argument, null.
    "translated": None,
    "reports": [f"{BRIDGE}::keepTranslation", f"{BRIDGE}::countError"],
    # Each report calls wp_trigger_error(), whose wp_trigger_error_run passes
    # ('', message, E_USER_NOTICE): countError ran once per report, and the
    # number fired by the other plugin was skipped.
    "footer": "<p>Last saved post: 0, errors: 2, term: 0, added: </p>",
    # trigger_error( $message, E_USER_NOTICE ) at the end of each report.
    "notices": 2,
}


def build(runtime: object, parent: Path) -> tuple[Path, dict[str, str]]:
    runtime.scaffold(["new", "plugin", SLUG, "--project", str(parent)])
    project = parent / SLUG
    source = project / "src/typed/core"
    (source / "Site.hx").write_text(SITE_SOURCE)
    (source / "Pages.hx").write_text(PAGES_SOURCE)
    (source / "Task.hx").write_text(TASK_SOURCE)
    (source / "Seen.hx").write_text(SEEN_SOURCE)
    (source / "Posted.hx").write_text(POSTED_SOURCE)
    (source / "markup").mkdir(exist_ok=True)
    (source / "markup/LastPost.hx").write_text(LAST_POST_SOURCE)
    documents = runtime.command(project, "build")
    assert any(value.get("event") == "build-published" for value in documents), documents
    package = project / "dist" / f"{SLUG}.zip"
    with zipfile.ZipFile(package) as archive:
        names = archive.namelist()
        files = {name.removeprefix(f"{SLUG}/"): hashlib.sha256(archive.read(name)).hexdigest() for name in names}
    # CoreHooks exists only at compile time: the macro reads a registration's
    # contract from it, and the private runtime's dead-code elimination drops it.
    assert not [name for name in names if "CoreHooks" in name], names
    runtime_classes = [name for name in names if name.endswith("/typed/core/Pages.php")]
    assert len(runtime_classes) == 1, names
    return package, files


def exercise_plugin(site: object, package: Path, files: dict[str, str]) -> dict[str, object]:
    for helper in (
        "scripts/scaffold/plugin-zip-wordpress.php",
        "compiler/wordpress/runtime/activate-plugin.php",
        "scripts/wordpress-hooks/core-hooks-wordpress.php",
    ):
        site.copy(ROOT / helper, "/opt/wordpresshx/" + Path(helper).name)
    site.copy(package, f"/opt/wordpresshx/{SLUG}.zip")
    html, installed = site.php(
        "/opt/wordpresshx/plugin-zip-wordpress.php", "install", f"/opt/wordpresshx/{SLUG}.zip", "ziparchive", user="www-data", prints_html=True
    )
    # Plugin_Upgrader::install_strings: the message after a successful upload.
    assert "<p>Plugin installed successfully.</p>" in html, html
    assert installed.get("result") is True and installed.get("files") == files, installed
    _, activation = site.php("/opt/wordpresshx/activate-plugin.php", PLUGIN, BOOTSTRAP)
    assert activation.get("active") is True and activation.get("booted") is True, activation
    assert activation.get("error") is None and activation.get("outputBytes") == 0, activation
    _, probe = site.php("/opt/wordpresshx/core-hooks-wordpress.php", BRIDGE)
    first, second, task = (probe.get(name) for name in ("first", "second", "task"))
    escaped, plain = probe.get("escaped"), probe.get("plain")
    assert isinstance(escaped, int) and isinstance(plain, str) and plain.startswith("http") and "#" not in plain, probe
    assert isinstance(first, int) and isinstance(second, int) and isinstance(task, int) and first < second < task, probe
    assert probe == expected_probe(first, second, task, escaped, plain), json.dumps(probe, indent=2)
    _, debug = site.php("/opt/wordpresshx/core-hooks-wordpress.php", BRIDGE, "debug")
    assert debug == EXPECTED_DEBUG, json.dumps(debug, indent=2)
    _, removed = site.php("/opt/wordpresshx/plugin-zip-wordpress.php", "remove", PLUGIN, user="www-data")
    assert removed.get("deleted") is True and removed.get("error") is None, removed
    return {"hooks": sorted(probe["registrations"]), "doingItWrong": len(probe["reports"]), "debugReports": len(debug["reports"])}


def main() -> None:
    if len(sys.argv) != 2:
        raise SystemExit("usage: test-wordpress.py <packages/cli/build/wphx.js>")
    cli = Path(sys.argv[1]).resolve()
    runtime = plugin_production.Runtime(cli.parent, plugin_production.exact_environment(), cli.name)
    started = time.monotonic()
    contracts = core_contracts()
    with tempfile.TemporaryDirectory(prefix="wordpresshx-core-hooks-") as raw:
        scratch = Path(raw)
        package, files = build(runtime, scratch)
        built = time.monotonic()
        site = first_vertical.Site()
        try:
            site.start()
            _, install = site.php("/opt/wordpresshx/install.php")
            assert install == {"freshInstall": True, "installed": True, "seed": "sdk-090"}, install
            recorded = record_types(site, contracts, scratch)
            plugin = exercise_plugin(site, package, files)
        finally:
            site.down()
    print(
        json.dumps(
            {
                "check": "wordpresshx-core-hooks-wordpress-v2",
                "wordpress": "7.0",
                "typeRecorder": recorded,
                "plugin": plugin,
                "seconds": {"build": round(built - started), "wordpress": round(time.monotonic() - built)},
                "outcome": "passed",
            },
            sort_keys=True,
        )
    )


if __name__ == "__main__":
    main()
