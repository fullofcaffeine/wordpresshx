#!/usr/bin/env python3
"""A Haxe-only custom post type with typed post meta and two taxonomies, built by wphx and used in real WordPress 7.0.

The plugin source is Haxe only: a WordPress.plugin declaration with one post
type from the post type class Task, whose three fields are its post meta (a
String with a label, a Bool and an Int), a typed sanitize method for each
of them, and a capability that writing the Int needs; two taxonomies from
empty classes, the hierarchical Topic on tasks and core's posts and the flat
Label on tasks, each naming its post types by class or as `Post`; a
callback on `PostTypes.saved(Task)` that counts the saves of a request, a
second that takes the update flag, one on `PostTypes.restSaved(Task)`
that takes the creating flag, and two on `PostTypes.afterSave(Task)`, one
that takes nothing and counts the saves of a request and one that takes the
update flag, the last three reading the task's due date and topics, one on
`PostTypes.afterSave(Post)` for core's posts, and one on
`CoreHooks.wpAfterInsertPost`, the same action for every post type, all of
which a `the_title` filter shows. An `admin_footer_text` filter in
the markup package links to the post type's admin screens. The compiled wphx CLI given as the first
argument builds it; this script checks the generated registration, installs
the plugin on a fresh checksum-pinned WordPress 7.0/MySQL site with pretty
permalinks, activates it, and then:

- reads the registered post type, meta and taxonomies back through
  WordPress's own registries, the order of the two registrations on `init`,
  and the stored rewrite rules after activation;
- creates terms through the core REST API as an editor, a contributor, a
  subscriber and an anonymous visitor: a hierarchical term needs
  manage_categories and a flat one edit_posts (the taxonomies' default
  capabilities);
- creates, changes and reads a task with its meta and terms through the
  core REST API as a contributor, a second contributor, an editor, an
  administrator, a subscriber and an anonymous visitor, and reads the REST
  schema of the meta; the create's answer shows the one save of the task,
  and a core post with a topic shows none;
- sends the default estimate when creating a draft as a contributor. WordPress
  inserts the draft before it refuses the estimate, which still has no row.
  Omitting the estimate on a separate create succeeds;
- saves the task, which stores no estimate, as an editor and a contributor
  without manage_options, sending the estimate it reads (the default)
  alone, as text, with every other meta value unchanged, and with every
  other meta value and a change of one, as the block editor sends them:
  each save succeeds and stores nothing for the estimate; the same default
  sent over another stored estimate is still refused, the stored value is
  not, and an administrator's default is stored;
- writes meta as other PHP code would, with add_post_meta and
  update_post_meta, and asks map_meta_cap who may write each value;
- saves a task through the REST API and from PHP, and reads what the save
  callbacks saw: `save_post_<type>` before a REST save's meta, with the
  update flag, also from PHP; `rest_after_insert_<type>` after it, with the
  creating flag, only through REST; `wp_after_insert_post` once per save,
  from PHP and REST, after the terms and meta, with the update flag; the
  task's callbacks never for a core post, and the core post's callback once
  per save, not again for the revision that WordPress saves during an
  update on the same action, for which the callback of every post type runs
  twice;
- opens the task's URL, the archive and the term archives on the public site;
- as an administrator, finds the admin footer's links, server HXX with
  PostTypes.listUrl and PostTypes.newUrl of Task, Post and Page, at
  admin_url() of edit.php and post-new.php with ?post_type=task_board_task,
  without post_type and with ?post_type=page, and opens each list and each
  screen that adds a post through them; each list's own Add New button
  links where the footer does;
- as a contributor through the REST API, and with update_post_meta as other
  PHP code would, writes hostile text to each type of meta value: markup,
  control characters with NUL, serialized PHP and a million characters, and
  to the text value also character references and backslashes.
  It checks the stored value, the REST answers, and the settings page, whose
  intro, server HXX with a loader, shows an administrator the due date of
  each draft;
- creates, changes, trashes and deletes tasks and a page from the plugin's own
  code with Posts, through public routes, so that only the write itself checks
  the user: every field, read back through core's REST API, with quotes,
  backslashes and serialized text; markup from users with and without
  unfiltered_html, and from nobody; a write that stops halfway; and the writes
  of REFUSED_WRITES, after which nothing has changed. Each of those goes
  through on a copy of the plugin without the check that stops it. A callback
  of PostTypes.afterSave that creates a task and changes the saved one runs
  once, and more often on a copy without its guard;
- on a second plugin (plugin-content-reads.py), runs an import twice, and reads
  posts by ID, slug and meta value, with and without a permission check, and
  their stored and rendered content, for each kind of user;
- on a third plugin (plugin-content-fields.py), writes the excerpt, author, date,
  parent, featured image, categories and tags of posts, and restores posts from
  the trash, with and without the right for each;
- on a fourth plugin (plugin-content-hidden.py), asks for the posts of a type
  that is hidden from visitors, on the site, through the REST API and in
  wp-admin, as a visitor and as a user of each role; and shows the pages of a
  post type whose class has the name of the third plugin's, at the address
  that `urlSlug` gives;
- deactivates the plugin and checks that the type, the taxonomies and their
  URLs are gone;
- activates a copy of the plugin without its protections, on which every one
  of the hostile text checks must fail.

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
"Sorry, you are not allowed to edit the %s custom field.", except for a
value that would store what the stored row holds (which the plugin's
rest_pre_insert_<type> filter extends to the default, as a row would hold
it, on an update of a post without a row: PluginContentAdapter), or, when
the user may not edit the post at all, 'rest_cannot_edit', "Sorry, you are not
allowed to edit this post.", answering 401 to a visitor and 403 to a user;
a null value deletes the stored row, so the default reads again;
add_post_meta passes a value through sanitize_meta once, and WordPress
stores true as "1" and false as "". For the taxonomies: WP_Taxonomy fills
the rewrite defaults (with_front, hierarchical false, EP_NONE), the query
variable and the capabilities (manage, edit and delete_terms
manage_categories, assign_terms edit_posts), and get_taxonomy_labels
leaves out the labels of the other kind (parent_item of a flat taxonomy,
separate_items_with_commas of a hierarchical one) and adds menu_name and
template_name; the REST terms controller refuses a term that the user may
not create with 'rest_cannot_create', "Sorry, you are not allowed to create
terms in this taxonomy.", 401 to a visitor and 403 to a user; WP_Rewrite
writes `<slug>/([^/]+)/?$` for a term; wp_insert_post fires
save_post_<post type> once, and get_the_title applies the_title with the
post ID.
"""

from __future__ import annotations

import base64
import http.client
import json
import re
import shutil
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.parse
import urllib.request
from importlib import import_module
from pathlib import Path

SCRIPT_DIRECTORY = Path(__file__).resolve().parent
sys.path.insert(0, str(SCRIPT_DIRECTORY))
plugin_blocks = import_module("test-plugin-blocks")
settings_lane = import_module("test-plugin-settings")
content_reads = import_module("plugin-content-reads")
content_fields = import_module("plugin-content-fields")
content_hidden = import_module("plugin-content-hidden")

ROOT = Path(__file__).resolve().parents[2]
SLUG = "task-board"
PLUGIN = f"{SLUG}/{SLUG}.php"
BRIDGE = "Task\\Board\\PrivateBridge"
BOOTSTRAP = "Task\\Board\\Bootstrap"
POST_TYPE = "task_board_task"
TOPIC = "task_board_topic"
LABEL = "task_board_label"
PROBE = "/opt/wordpresshx/plugin-content-wordpress.php"

# Only REST-enabled registrations share a hook with a core controller.
HIDDEN_NAMES_SOURCE = """package task.board;

import wordpresshx.WordPress;

final class Site {
\tpublic static final definition = WordPress.plugin({
\t\tpostTypes: [PostTypes.of(Task, {name: "comment", hiddenFromVisitors: true})],
\t\ttaxonomies: [Taxonomies.of(Topic, {name: "user", postTypes: [Task]})]
\t});
}
"""

SITE_SOURCE = """package task.board;

import task.board.markup.DueList;
import task.board.markup.TaskLinks;
import wordpresshx.CoreHooks;
import wordpresshx.WordPress;

/** A task board: one post type whose fields are its post meta, two taxonomies, and a callback for each saved task. */
final class Site {
\tpublic static final definition = WordPress.plugin({
\t\tpostTypes: [
\t\t\tPostTypes.of(Task, {
\t\t\t\tplural: "Tasks",
\t\t\t\tmenuIcon: "list-view",
\t\t\t\thasArchive: true,
\t\t\t\tsanitize: {due: Tasks.cleanDue, done: Tasks.keepDone, estimate: Tasks.cleanEstimate},
\t\t\t\tauth: {estimate: ManageOptions}
\t\t\t})
\t\t],
\t\ttaxonomies: [
\t\t\tTaxonomies.of(Topic, {postTypes: [Task, Post], hierarchical: true}),
\t\t\tTaxonomies.of(Label, {postTypes: [Task]})
\t\t],
\t\tsettings: [
\t\t\tSettingsPage.of(BoardSettings, {sanitize: {compact: Tasks.keepDone}, intro: DueList.intro, load: Drafts.due})
\t\t],
\t\troutes: [
\t\t\tRest.post("/tasks", Public, TaskWrites.add),
\t\t\tRest.post("/tasks/unchecked", Public, TaskWrites.addUnchecked),
\t\t\tRest.post("/pages/{id}", Public, TaskWrites.page),
\t\t\tRest.post("/tasks/{id}", Public, TaskWrites.save),
\t\t\tRest.post("/tasks/{id}/unchecked", Public, TaskWrites.saveUnchecked)
\t\t],
\t\thooks: [
\t\t\tHook.action(PostTypes.saved(Task), Tasks.countSave),
\t\t\tHook.action(PostTypes.saved(Task), Tasks.noteSave),
\t\t\tHook.action(PostTypes.restSaved(Task), Tasks.noteRestSave),
\t\t\tHook.action(PostTypes.afterSave(Task), Tasks.countAfterSave, 9),
\t\t\tHook.action(PostTypes.afterSave(Task), Tasks.noteAfterSave),
\t\t\tHook.action(PostTypes.afterSave(Post), Tasks.notePostSave),
\t\t\tHook.action(CoreHooks.wpAfterInsertPost, Tasks.countAnySave, 9),
\t\t\tHook.filter(CoreHooks.adminFooterText, TaskLinks.footer),
\t\t\tHook.filter(Hooks.theTitle, Tasks.showSaves)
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

import wordpresshx.api.Posts;
import wordpresshx.api.Terms;

/** What WordPress calls for the task meta and for saved tasks. */
final class Tasks {
\tstatic var saves = 0;
\tstatic var savedTask = 0;
\tstatic var saveNote = "";
\tstatic var restNote = "";
\tstatic var afterSaves = 0;
\tpublic static var afterNote = "";
\tstatic var finishes = 0;
\tstatic var savedPost = 0;
\tstatic var postNote = "";
\tstatic var anySaves = 0;

\t/** The first 200 characters of the due date, without spaces at either end; applied to its own result it changes nothing. */
\tpublic static function cleanDue(value:String):String {
\t\tTaskWrites.cleanings++;
\t\treturn StringTools.trim(StringTools.trim(value).substr(0, 200));
\t}

\t/** After WordPress saves a task: one more save in this request. */
\tpublic static function countSave(postId:Int):Void {
\t\tsaves++;
\t\tsavedTask = postId;
\t}

\t/** After WordPress saves a task: whether it updated one, and its due date as the save left it. */
\tpublic static function noteSave(postId:Int, update:Bool):Void {
\t\tsaveNote = "update " + update + ", due " + due(postId);
\t}

\t/** After the REST API saves a task and has written its terms and meta: whether it created it, its due date and its topics. */
\tpublic static function noteRestSave(postId:Int, creating:Bool):Void {
\t\tfinal task = Posts.find(Task, postId);
\t\tfinal topics = Terms.forPost(Topic, task);
\t\trestNote = "; rest create " + creating + ", due " + due(postId) + ", topics " + (topics == null ? -1 : topics.length);
\t}

\t/** After every save of a task, from PHP or REST, before noteAfterSave (priority 9): one more save in this request. */
\tpublic static function countAfterSave():Void {
\t\tafterSaves++;
\t}

\t/** After every save of a task, from PHP or REST, with its terms and meta written: the saves so far in this request, whether it updated one, its due date and its topics. */
\tpublic static function noteAfterSave(postId:Int, update:Bool):Void {
\t\tfinal task = Posts.find(Task, postId);
\t\tfinal topics = Terms.forPost(Topic, task);
\t\t// Every write below saves a task with this title again. The limit is only for the copy of the plugin whose adapter calls this method for them too.
\t\tif (task != null && StringTools.startsWith(task.title, "Finish on save") && finishes < 4) {
\t\t\tfinishes++;
\t\t\tfinal next = Posts.create(Task, {title: "Finish on save, next"});
\t\t\tfinal done = Posts.update(task, {title: "Finish on save, done", meta: {done: true}});
\t\t\tafterNote = "; finished " + finishes + (next.match(Created(_)) && done.match(Updated(_)) ? "" : ", not written");
\t\t\treturn;
\t\t}
\t\tafterNote = "; after " + afterSaves + ", update " + update + ", due " + due(postId) + ", topics " + (topics == null ? -1 : topics.length);
\t}

\t/** After every save of a core post: whether it updated one, and how often the task callback above has run in this request. */
\tpublic static function notePostSave(postId:Int, update:Bool):Void {
\t\tsavedPost = postId;
\t\tpostNote = postNote == "" ? " (post update " + update + ", task after-saves " + afterSaves + ", any saves " + anySaves + ")" : " (post saved twice)";
\t}

\t/** After every save of any post type, revisions too, before notePostSave (priority 9): one more in this request. */
\tpublic static function countAnySave(postId:Int):Void {
\t\tanySaves++;
\t}

\t/** The title of the task or post saved in this request, with the number of its saves and what the save callbacks saw. */
\tpublic static function showSaves(title:String, postId:Int):String {
\t\treturn postId == savedTask ? title + " (saved " + saves + ", " + saveNote + restNote + afterNote + ")" : postId == savedPost ? title + postNote : title;
\t}

\t/** The due date as digits, so that the title shows it as it is; `none` for the default. */
\tstatic function due(postId:Int):String {
\t\tfinal task = Posts.find(Task, postId);
\t\treturn task == null ? "unreadable" : task.meta.due == "" ? "none" : StringTools.replace(task.meta.due, "-", "");
\t}

\t/** A Bool as it is, for the task meta and the settings: a sanitize method for each type of field goes through the PHP quality gate of `wphx build`. */
\tpublic static function keepDone(value:Bool):Bool {
\t\treturn value;
\t}

\t/** A client that knows no estimate sends -1; it is stored as 0. */
\tpublic static function cleanEstimate(value:Int):Int {
\t\treturn value == -1 ? 0 : value;
\t}
}
"""

# Writes of tasks and pages with Posts, each from a public route, so that the write itself decides who may.
TASK_WRITES_SOURCE = """package task.board;

import wordpresshx.api.Post;
import wordpresshx.api.PostCreate;
import wordpresshx.api.PostDate;
import wordpresshx.api.PostOf;
import wordpresshx.api.PostRemoval;
import wordpresshx.api.PostStatus;
import wordpresshx.api.PostUpdate;
import wordpresshx.api.Posts;

/** What a request does to a task; a field left out stays as it is, and `act` left out changes the task. */
typedef TaskChanges = {
\tfinal ?act:String;
\tfinal ?title:String;
\tfinal ?content:String;
\tfinal ?slug:String;
\tfinal ?status:String;
\t/** The slugs of the topics, with spaces between them. */
\tfinal ?topics:String;
\tfinal ?labels:String;
\tfinal ?due:String;
\tfinal ?done:Bool;
\tfinal ?estimate:Int;
}

/** What a write answered: the post as it is stored, how often the sanitize method of `due` ran in this request, and what Tasks saw after the save. */
typedef TaskWritten = {
\tfinal result:String;
\tfinal id:Int;
\tfinal status:String;
\tfinal title:String;
\tfinal slug:String;
\tfinal due:String;
\tfinal done:Bool;
\tfinal estimate:Int;
\tfinal cleanings:Int;
\tfinal note:String;
}

/** Writes of tasks and of WordPress's own posts. */
final class TaskWrites {
\t/** How often Tasks.cleanDue ran. */
\tpublic static var cleanings = 0;

\t/** A new task, for the user who sends the request. */
\tpublic static function add(body:TaskChanges):TaskWritten {
\t\treturn created(Posts.create(Task, {
\t\t\ttitle: body.title,
\t\t\tcontent: body.content,
\t\t\tslug: body.slug,
\t\t\tstatus: status(body),
\t\t\tterms: [{taxonomy: Topic, slugs: slugs(body.topics)}, {taxonomy: Label, slugs: slugs(body.labels)}],
\t\t\tmeta: {due: body.due, done: body.done, estimate: body.estimate}
\t\t}));
\t}

\t/** A new task, for nobody. */
\tpublic static function addUnchecked(body:TaskChanges):TaskWritten {
\t\treturn created(Posts.createWithoutPermissionCheck(Task, {
\t\t\ttitle: body.title,
\t\t\tcontent: body.content,
\t\t\tslug: body.slug,
\t\t\tstatus: status(body),
\t\t\tterms: {taxonomy: Topic, slugs: slugs(body.topics)},
\t\t\tmeta: {due: body.due}
\t\t}));
\t}

\t/** For the user who sends the request, as they may read the task. */
\tpublic static function save(id:Int, body:TaskChanges):Null<TaskWritten> {
\t\tfinal task = Posts.find(Task, id);
\t\treturn if (task == null) null; else switch body.act {
\t\t\tcase "trash": removed(Posts.trash(task));
\t\t\tcase "delete": removed(Posts.deletePermanently(task));
\t\t\tcase _: updated(Posts.update(task, {
\t\t\t\t\ttitle: body.title,
\t\t\t\t\tcontent: body.content,
\t\t\t\t\tslug: body.slug,
\t\t\t\t\tstatus: status(body),
\t\t\t\t\tterms: [{taxonomy: Topic, slugs: slugs(body.topics)}, {taxonomy: Label, slugs: slugs(body.labels)}],
\t\t\t\t\tmeta: {due: body.due, done: body.done, estimate: body.estimate}
\t\t\t\t}));
\t\t};
\t}

\t/** For nobody, as in a cron job that kept the task from an earlier run: any ID, whatever became of the post since. */
\tpublic static function saveUnchecked(id:Int, body:TaskChanges):TaskWritten {
\t\tfinal kept:PostOf<Task> = {
\t\t\tid: id,
\t\t\tstatus: Publish,
\t\t\ttitle: "",
\t\t\tslug: "",
\t\t\tlink: "",
\t\t\tdate: PostDate.none(),
\t\t\tauthorId: 0,
\t\t\tparentId: 0,
\t\t\tmenuOrder: 0,
\t\t\tmodified: PostDate.none(),
\t\t\tmeta: {}
\t\t};
\t\treturn switch body.act {
\t\t\tcase "trash": removed(Posts.trashWithoutPermissionCheck(kept));
\t\t\tcase "delete": removed(Posts.deletePermanentlyWithoutPermissionCheck(kept));
\t\t\tcase _: updated(Posts.updateWithoutPermissionCheck(kept, {
\t\t\t\t\ttitle: body.title,
\t\t\t\t\tstatus: status(body),
\t\t\t\t\tmeta: {due: body.due, done: body.done, estimate: body.estimate}
\t\t\t\t}));
\t\t};
\t}

\t/** A new page of WordPress, or a change of one, or its removal. */
\tpublic static function page(id:Int, body:TaskChanges):Null<TaskWritten> {
\t\tif (id == 0) {
\t\t\treturn switch Posts.create(Page, {title: body.title, content: body.content, status: status(body)}) {
\t\t\t\tcase Created(page): core("created", page);
\t\t\t\tcase Refused(reason): nothing("refused", Std.string(reason));
\t\t\t\tcase Failed(_, failure): nothing("failed", failure.code);
\t\t\t};
\t\t}
\t\tfinal page = Posts.find(Page, id);
\t\treturn if (page == null) null; else if (body.act == "delete") removed(Posts.deletePermanently(page)); else
\t\t\tswitch Posts.update(page, {title: body.title, status: status(body)}) {
\t\t\t\tcase Updated(saved): core("updated", saved);
\t\t\t\tcase Refused(reason): nothing("refused", Std.string(reason));
\t\t\t\tcase Failed(failure): nothing("failed", failure.code);
\t\t\t};
\t}

\tstatic function slugs(text:Null<String>):Null<Array<String>> {
\t\treturn text == null ? null : text == "" ? [] : text.split(" ");
\t}

\tstatic function status(body:TaskChanges):Null<PostStatus> {
\t\treturn switch body.status {
\t\t\tcase "publish": Publish;
\t\t\tcase "future": Future;
\t\t\tcase "draft": Draft;
\t\t\tcase "pending": Pending;
\t\t\tcase "private": Private;
\t\t\tcase _: null;
\t\t};
\t}

\tstatic function created(written:PostCreate<PostOf<Task>>):TaskWritten {
\t\treturn switch written {
\t\t\tcase Created(task): answer("created", task);
\t\t\tcase Refused(reason): nothing("refused", Std.string(reason));
\t\t\tcase Failed(null, failure): nothing("failed", failure.code);
\t\t\tcase Failed(task, failure): answer("failed", task, failure.code);
\t\t};
\t}

\tstatic function updated(written:PostUpdate<PostOf<Task>>):TaskWritten {
\t\treturn switch written {
\t\t\tcase Updated(task): answer("updated", task);
\t\t\tcase Refused(reason): nothing("refused", Std.string(reason));
\t\t\tcase Failed(failure): nothing("failed", failure.code);
\t\t};
\t}

\tstatic function removed(written:PostRemoval):TaskWritten {
\t\treturn switch written {
\t\t\tcase Removed: nothing("removed");
\t\t\tcase Refused(reason): nothing("refused", Std.string(reason));
\t\t\tcase Failed: nothing("failed");
\t\t};
\t}

\tstatic function answer(result:String, task:PostOf<Task>, ?code:String):TaskWritten {
\t\treturn {
\t\t\tresult: result,
\t\t\tid: task.id,
\t\t\t// In the trash there is none, which only a copy of the plugin without its checks answers.
\t\t\tstatus: task.status == null ? "none" : task.status.toString(),
\t\t\ttitle: task.title,
\t\t\tslug: task.slug,
\t\t\tdue: task.meta.due,
\t\t\tdone: task.meta.done,
\t\t\testimate: task.meta.estimate,
\t\t\tcleanings: cleanings,
\t\t\tnote: code == null ? Tasks.afterNote : code
\t\t};
\t}

\tstatic function core(result:String, page:Post):TaskWritten {
\t\treturn {
\t\t\tresult: result,
\t\t\tid: page.id,
\t\t\tstatus: page.status.toString(),
\t\t\ttitle: page.title,
\t\t\tslug: page.slug,
\t\t\tdue: "",
\t\t\tdone: false,
\t\t\testimate: 0,
\t\t\tcleanings: cleanings,
\t\t\tnote: page.type.toString()
\t\t};
\t}

\tstatic function nothing(result:String, note = ""):TaskWritten {
\t\treturn {
\t\t\tresult: result,
\t\t\tid: 0,
\t\t\tstatus: "",
\t\t\ttitle: "",
\t\t\tslug: "",
\t\t\tdue: "",
\t\t\tdone: false,
\t\t\testimate: 0,
\t\t\tcleanings: cleanings,
\t\t\tnote: note
\t\t};
\t}
}
"""

# A settings page, whose intro shows the administrator the due date of every draft, as the contributors wrote it: the
# loader returns the post meta as a list of texts, and server HXX prints each as text and in an attribute.
BOARD_SETTINGS_SOURCE = """package task.board;

/** The plugin's settings page. */
@:structInit final class BoardSettings {
\tpublic final heading = "Drafts";
\tpublic final compact = false;
}
"""

DRAFTS_SOURCE = """package task.board;

import wordpresshx.api.Posts;

/** The draft tasks. */
final class Drafts {
\t/** The due date of each draft task, the oldest first. */
\tpublic static function due():Array<String> {
\t\treturn [for (task in Posts.list(Task, {status: Draft, perPage: 100, order: Asc})) task.meta.due];
\t}
}
"""

DUE_LIST_SOURCE = """package task.board.markup;

import task.board.BoardSettings;
import wordpress.hx.hxx.ServerMarkup;

/** The settings page's intro: the due date of each draft task. */
final class DueList {
\tpublic static function intro(settings:BoardSettings, dates:Array<String>):ServerMarkup {
\t\treturn <ul id="task-board-due"><for {date in shown(dates)}><li title={date}>{date}</li></for></ul>;
\t}

\t/** The dates as the page shows them: a draft without one says so. */
\tstatic function shown(dates:Array<String>):Array<String> {
\t\tfinal texts:Array<String> = [];
\t\tfor (date in dates) {
\t\t\ttexts.push(date == "" ? "No date" : date);
\t\t}
\t\treturn texts;
\t}
}
"""

TOPIC_SOURCE = """package task.board;

/** A topic of tasks and posts: the hierarchical taxonomy `task_board_topic`. */
@:structInit final class Topic {}
"""

# The admin footer, server HXX in the markup package: links to the task list and to Add New, which
# PostTypes.listUrl and PostTypes.newUrl make with admin_url() from the post type name.
TASK_LINKS_SOURCE = """package task.board.markup;

import task.board.Task;
import wordpress.hx.hxx.ServerMarkup;
import wordpresshx.WordPress.PostTypes;

/** The admin footer's text: links to the task, post and page screens in place of WordPress's thanks, unless a filter emptied it. */
final class TaskLinks {
\tpublic static function footer(text:String):ServerMarkup {
\t\treturn <span id="task-board-links"><if {"" != text}>
\t\t\t<a href={PostTypes.listUrl(Task)}>All tasks</a> <a href={PostTypes.newUrl(Task)}>Add a task</a>
\t\t\t<a href={PostTypes.listUrl(Post)}>All posts</a> <a href={PostTypes.newUrl(Post)}>Add a post</a>
\t\t\t<a href={PostTypes.listUrl(Page)}>All pages</a> <a href={PostTypes.newUrl(Page)}>Add a page</a>
\t\t</if></span>;
\t}
}
"""
ADMIN_URL = "http://wordpresshx.test/wp-admin/"
# The footer as WordPress 7.0 prints it on every admin screen (wp-admin/admin-footer.php): each link is
# admin_url() of the screen's path after esc_url, edit.php and post-new.php with ?post_type=<name>, and without it
# for core's post. Server HXX drops the whitespace between the lines of the source, and keeps the space between links.
TASK_LINKS = (
    f'<span id="task-board-links"><a href="{ADMIN_URL}edit.php?post_type={POST_TYPE}">All tasks</a> '
    f'<a href="{ADMIN_URL}post-new.php?post_type={POST_TYPE}">Add a task</a>'
    f'<a href="{ADMIN_URL}edit.php">All posts</a> <a href="{ADMIN_URL}post-new.php">Add a post</a>'
    f'<a href="{ADMIN_URL}edit.php?post_type=page">All pages</a> <a href="{ADMIN_URL}post-new.php?post_type=page">Add a page</a></span>'
)

LABEL_SOURCE = """package task.board;

/** A label of tasks: the flat taxonomy `task_board_label`. */
@:structInit final class Label {}
"""

# Test harness only: the lane serves WordPress over plain HTTP on 127.0.0.1,
# where WordPress disables application passwords unless a site opts in.
LANE_MU_PLUGIN = """<?php
add_filter( 'wp_is_application_passwords_available', '__return_true' );
// The checks replace these files: PHP reads each again at once, not after the two seconds of OPcache.
foreach ( array( 'private/wordpresshx/runtime/wphx_internal/*/wordpresshx/api/_php/PhpTyped*.php', 'includes/PrivateBridge.php' ) as $files ) {
\tforeach ( glob( WP_PLUGIN_DIR . '/task-board/' . $files ) as $file ) {
\t\tfunction_exists( 'opcache_invalidate' ) && opcache_invalidate( $file, true );
\t}
}
// What another plugin or wp-config.php can do to a write, for a request that asks for it.
switch ( $_SERVER['HTTP_X_LANE'] ?? '' ) {
\tcase 'own-capabilities':
\t\t// Capabilities of the post type and the taxonomies that no role has, also the administrator's.
\t\tadd_filter( 'register_post_type_args', static fn( $args, $type ) => 'task_board_task' === $type ? array( 'capabilities' => array( 'create_posts' => 'create_board_tasks' ), 'map_meta_cap' => true ) + $args : $args, 10, 2 );
\t\tadd_filter( 'register_taxonomy_args', static fn( $args, $name ) => 0 === strpos( $name, 'task_board_' ) ? array( 'capabilities' => array( 'assign_terms' => 'assign_board_terms' ) ) + $args : $args, 10, 2 );
\t\tbreak;
\tcase 'one-term':
\t\tadd_filter( 'map_meta_cap', static fn( $caps, $cap, $user, $args ) => 'assign_term' === $cap && 'quarterly' === get_term( $args[0] )->slug ? array( 'do_not_allow' ) : $caps, 10, 4 );
\t\tbreak;
\tcase 'publish-only':
\t\tadd_filter( 'user_has_cap', static fn( $has ) => array( 'edit_published_posts' => false ) + $has );
\t\tbreak;
\tcase 'no-trash':
\t\tdefine( 'EMPTY_TRASH_DAYS', 0 );
\t\tbreak;
\tcase 'old-template':
\t\t// A page keeps the template of a theme that the site no longer has.
\t\tadd_filter( 'get_post_metadata', static fn( $value, $id, $key ) => '_wp_page_template' === $key ? 'gone.php' : $value, 10, 3 );
\t\tbreak;
\tcase 'excerpts':
\t\t// Then WordPress stores no page without a title, content and excerpt, as no post.
\t\tadd_action( 'init', static fn() => add_post_type_support( 'page', 'excerpt' ) );
\t\tbreak;
\tcase 'lost-meta':
\t\tadd_filter( 'add_post_metadata', static fn( $check, $id, $key ) => '_task_board_due' === $key ? false : $check, 10, 3 );
\t\tbreak;
}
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

# The default capabilities of a taxonomy (WP_Taxonomy::set_props).
TERM_CAPABILITIES = {
    "manage_terms": "manage_categories",
    "edit_terms": "manage_categories",
    "delete_terms": "manage_categories",
    "assign_terms": "edit_posts",
}


def registered_taxonomy(object_type: list[str], hierarchical: bool, slug: str, labels: dict[str, object]) -> dict[str, object]:
    return {
        "objectType": object_type,
        "public": True,
        "hierarchical": hierarchical,
        "showInRest": True,
        "restBase": False,
        "showAdminColumn": True,
        "queryVar": f"task_board_{slug}",
        "rewrite": {"slug": slug, "with_front": True, "hierarchical": False, "ep_mask": 0},
        "cap": TERM_CAPABILITIES,
        "labels": labels,
    }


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
    "taxonomyRegistration": 10,
    # Callbacks of one priority run in the order they were added: the settings, then the taxonomies.
    "initOrder": ["register_settings", "register_taxonomies", "register_post_types"],
    "saveHook": 10,
    "postSaveHook": False,
    # PostTypes.saved with the update flag takes save_post_<type>'s three arguments, and PostTypes.restSaved
    # rest_after_insert_<type>'s three, though the callbacks take two (the adapter leaves out the WP_Post
    # and the WP_REST_Request).
    "noteSave": [10, 3],
    "noteRestSave": [10, 3],
    # PostTypes.afterSave is wp_after_insert_post, which WordPress fires for every post type: the adapter
    # takes the post ID, the WP_Post, whose type it checks, and the update flag.
    "noteAfterSave": [10, 3],
    "notePostSave": [10, 3],
    # A callback that takes nothing: its adapter still takes the WP_Post, the second argument.
    "countAfterSave": [9, 2],
    # CoreHooks.wpAfterInsertPost passes its callback the post ID of every post type.
    "countAnySave": [9, 1],
    "afterSaveOnTypeHooks": False,
    # The filter that leaves an unchanged value of estimate, the one field with an auth capability, out of a
    # REST update takes rest_pre_insert_<type>'s two arguments.
    "restUnchanged": [10, 2],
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
    "taxonomies": {
        TOPIC: registered_taxonomy(
            [POST_TYPE, "post"],
            True,
            "topic",
            {
                "name": "Topics",
                "singular_name": "Topic",
                "parent_item": "Parent Topic",
                "separate_items_with_commas": None,
                "back_to_items": "&larr; Go to Topics",
                "menu_name": "Topics",
                "template_name": "Topic Archives",
            },
        ),
        LABEL: registered_taxonomy(
            [POST_TYPE],
            False,
            "label",
            {
                "name": "Labels",
                "singular_name": "Label",
                "parent_item": None,
                "separate_items_with_commas": "Separate labels with commas",
                "back_to_items": "&larr; Go to Labels",
                "menu_name": "Labels",
                "template_name": "Label Archives",
            },
        ),
    },
    "taskTaxonomies": [TOPIC, LABEL],
    "postHasTopic": True,
    "postHasLabel": False,
}

# Two of the rules WP_Rewrite writes for the permastruct task/%task_board_task%
# with an archive: the archive and one task (with an optional page number).
EXPECTED_RULES = {
    "task": {
        "task/?$": f"index.php?post_type={POST_TYPE}",
        "task/([^/]+)(?:/([0-9]+))?/?$": f"index.php?{POST_TYPE}=$matches[1]&page=$matches[2]",
    },
    # One term of each taxonomy, at its permastruct <slug>/%<taxonomy>%.
    "topic": {"topic/([^/]+)/?$": f"index.php?{TOPIC}=$matches[1]"},
    "label": {"label/([^/]+)/?$": f"index.php?{LABEL}=$matches[1]"},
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
CANNOT_CREATE_TERM = {"code": "rest_cannot_create", "message": "Sorry, you are not allowed to create terms in this taxonomy."}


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


INT_KIND = "an Int from -2147483648 to 2147483647, or its sanitize method returned one"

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
    "doneFalse": {"added": True, "stored": stored("0"), "doingItWrong": []},
    "doneNull": {"added": True, "stored": stored("0"), "doingItWrong": reported("_task_board_done", "done", "a Bool")},
    "doneArray": {"added": True, "stored": stored("0"), "doingItWrong": reported("_task_board_done", "done", "a Bool")},
    "doneYes": {"added": True, "stored": stored("0"), "doingItWrong": reported("_task_board_done", "done", "a Bool")},
    "estimateInt": {"added": True, "stored": stored("8"), "doingItWrong": []},
    "estimateText": {"added": True, "stored": stored("13"), "doingItWrong": []},
    "estimateNegativeText": {"added": True, "stored": stored("-3"), "doingItWrong": []},
    # The Haxe method turns -1 into 0, without a report.
    "estimateUnknown": {"added": True, "stored": stored("0"), "doingItWrong": []},
    "estimateUnknownText": {"added": True, "stored": stored("0"), "doingItWrong": []},
    # WordPress passes anything to a sanitize callback; what is no Int never reaches the Haxe method.
    "estimateNull": {"added": True, "stored": stored("1"), "doingItWrong": reported("_task_board_estimate", "estimate", INT_KIND)},
    "estimateArray": {"added": True, "stored": stored("1"), "doingItWrong": reported("_task_board_estimate", "estimate", INT_KIND)},
    "estimateTrue": {"added": True, "stored": stored("1"), "doingItWrong": reported("_task_board_estimate", "estimate", INT_KIND)},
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
        '"hasArchive":true',
        '"hasArchive":true,"hiddenFromVisitors":true',
        "plugin post type task.board.Task is hidden from visitors but has an archive, comments or trackbacks",
    ),
    (
        '"custom-fields"',
        '"excerpt"',
        "plugin post type task.board.Task has post meta but does not support custom-fields, without which WordPress leaves the meta "
        "out of its REST API",
    ),
    (
        '{"capability":"manage_options","endColumn"',
        '{"capability":"exist","endColumn"',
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
        '"name":"task_board_task"',
        '"name":"user"',
        "plugin post type task.board.Task name user is not a unique post type name that WordPress accepts and does not use itself",
    ),
    (
        '"kind":{"default":"","type":"string"}',
        '"kind":{"default":false,"type":"boolean"}',
        "plugin post type task.board.Task meta due sanitize callback task.board.Tasks.cleanDue must accept and return the meta type",
    ),
    # Values that the generated PHP prints as they are: the URL slug, the
    # menu icon, the names and labels, the derived name and key, and the
    # editor features.
    ('"slug":"task"', '"slug":"tasks"', "plugin post type task.board.Task URL slug tasks is not the one its class gives"),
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
    # The taxonomies: a name of WordPress itself, a name that the post type has, a name that is not
    # the derived one, a post type that is neither the plugin's nor post or page, no post type, a
    # URL slug of the post type, and display text.
    (
        '"name":"task_board_topic"',
        '"name":"category"',
        "plugin taxonomy task.board.Topic name category is not a unique taxonomy name that WordPress accepts and does not use itself",
    ),
    (
        '"name":"task_board_topic"',
        '"name":"comment"',
        "plugin taxonomy task.board.Topic name comment is not a unique taxonomy name that WordPress accepts and does not use itself",
    ),
    (
        '"name":"task_board_label"',
        '"name":"task_board_task"',
        "plugin taxonomy task.board.Label name task_board_task is not a unique taxonomy name that WordPress accepts and does not use itself",
    ),
    ('"name":"task_board_label"', '"name":"task_board_tag"', "plugin taxonomy task.board.Label name task_board_tag is not the one its class gives"),
    (
        '"postTypes":["task_board_task","post"]',
        '"postTypes":["task_board_task","attachment"]',
        "plugin taxonomy task.board.Topic post type attachment is not a post type of the plugin, post or page, named once",
    ),
    ('"postTypes":["task_board_task"]', '"postTypes":[]', "plugin taxonomy task.board.Label is attached to no post type"),
    (
        '"namedTaxonomy":false,"plural":"Topics","postTypes":["task_board_task","post"],"singular":"Topic","slug":"topic"',
        '"namedSlug":true,"namedTaxonomy":false,"plural":"Topics","postTypes":["task_board_task","post"],"singular":"Topic","slug":"task"',
        "plugin taxonomy task.board.Topic URL slug task is not a unique one that WordPress accepts and does not use itself",
    ),
    (
        '"plural":"Topics"',
        '"plural":"<b>Topics</b>"',
        "plugin taxonomy task.board.Topic singular or plural is outside the plain-text alphabet WordPress prints as HTML",
    ),
    (
        '"key":"_task_board_done"',
        '"key":"_task_board_other"',
        "plugin post type task.board.Task meta done key _task_board_other is not the one its field gives",
    ),
    # The contracts of PostTypes.saved and PostTypes.restSaved place an argument that no callback takes; the
    # adapter takes each argument from the place the contract gives, so only their own shapes, on a post
    # type of the plugin, post or page, pass.
    (
        '{"name":"request","type":"Skipped"}',
        '{"name":"request","type":"Int"}',
        "plugin hook contract rest_after_insert_task_board_task passes an argument that no callback takes, but is not the contract "
        "of a saved post",
    ),
    (
        "rest_after_insert_task_board_task",
        "rest_after_insert_shop_order",
        "plugin hook contract rest_after_insert_shop_order is the contract of a saved post of shop_order, which is not a post type "
        "of the plugin, post or page",
    ),
    # A callback is checked against the arguments that the contract does not skip, in order.
    (
        '"methodName":"noteRestSave","parameters":[{"name":"postId","type":"Int"},{"name":"creating","type":"Bool"}]',
        '"methodName":"noteRestSave","parameters":[{"name":"postId","type":"Int"},{"name":"creating","type":"Int"}]',
        "plugin hook callback task.board.Tasks.noteRestSave parameter creating does not match rest_after_insert_task_board_task",
    ),
    (
        '"methodName":"noteSave","parameters":[{"name":"postId","type":"Int"},{"name":"update","type":"Bool"}]',
        '"methodName":"noteSave","parameters":[{"name":"postId","type":"Int"},{"name":"update","type":"Bool"},{"name":"extra","type":"Bool"}]',
        "plugin hook callback task.board.Tasks.noteSave takes more arguments than save_post_task_board_task passes",
    ),
    # countSave also on rest_after_insert_<type>, where the post ID is the WP_Post's: its one adapter cannot serve both.
    (
        '"hook":"the_title","kind":"filter","postType":null,"priority":10}]',
        '"hook":"the_title","kind":"filter","postType":null,"priority":10},{"callback":{"className":"task.board.Tasks","endColumn":3,'
        '"endLine":28,"methodName":"countSave","parameters":[{"name":"postId","type":"Int"}],"returnType":"Void","settings":[],'
        '"sourcePath":"src/task/board/Tasks.hx","startColumn":2,"startLine":25},"hook":"rest_after_insert_task_board_task",'
        '"kind":"action","postType":null,"priority":10}]',
        "plugin hook callback task.board.Tasks.countSave is registered on hooks that pass its parameters from different places",
    ),
    # A registration of PostTypes.afterSave runs its callback only for posts of the post type it records, on
    # wp_after_insert_post, which WordPress fires for every post type: a post type that is not the plugin's, post
    # or page, a post type on another hook, and none all fail.
    (
        '"postType":"task_board_task"',
        '"postType":"shop_order"',
        "plugin hook wp_after_insert_post runs task.board.Tasks.countAfterSave for posts of shop_order, which is not a post type "
        "of the plugin, post or page",
    ),
    (
        '"hook":"wp_after_insert_post","kind":"action","postType":"post"',
        '"hook":"save_post_post","kind":"action","postType":"post"',
        "plugin hook save_post_post names a post type, which only a registration of PostTypes.afterSave on wp_after_insert_post does",
    ),
    # Without its post type, the callback is checked against CoreHooks.wpAfterInsertPost's contract, whose second
    # argument is the post.
    (
        '"postType":"post"',
        '"postType":null',
        "plugin hook callback task.board.Tasks.notePostSave parameter update does not match wp_after_insert_post",
    ),
    # A registration of a post type is an action; its callback runs for one post type only, and is no lifecycle
    # callback, whose adapter would wait for the post that activation does not pass; and no contract may hold the
    # WP_Post whose type the adapter checks.
    (
        '"kind":"action","postType":"post"',
        '"kind":"filter","postType":"post"',
        "plugin hook wp_after_insert_post of a post type is a filter, not an action",
    ),
    (
        '"methodName":"notePostSave"',
        '"methodName":"noteAfterSave"',
        "plugin hook callback task.board.Tasks.noteAfterSave is registered on hooks that pass its parameters from different places",
    ),
    (
        '"activate":null',
        '"activate":{"className":"task.board.Tasks","endColumn":3,"endLine":45,"methodName":"countAfterSave","parameters":[],'
        '"returnType":"Void","settings":[],"sourcePath":"src/task/board/Tasks.hx","startColumn":2,"startLine":43}',
        "plugin activation callback task.board.Tasks.countAfterSave is also a callback of PostTypes.afterSave, whose generated PHP "
        "runs it only with the post that wp_after_insert_post passes",
    ),
    (
        '{"name":"request","type":"Skipped"}',
        '{"name":"request","type":"PostOfType"}',
        "plugin hook contract rest_after_insert_task_board_task passes an argument that no callback takes, but is not the contract "
        "of a saved post",
    ),
    # Nothing checks a link in a route's answer or in a request's body, so only a loader's result may hold one.
    (
        '{"name":"note","type":"String"}',
        '{"name":"note","type":"ValidatedUrl"}',
        "only a loader's result holds rendered content or a link",
    ),
    (
        '{"name":"act","optional":true,"type":"String"}',
        '{"name":"act","optional":true,"type":"ValidatedUrl"}',
        "only a loader's result holds rendered content or a link",
    ),
    # PHP method names ignore case: dUe would share the generated methods of due.
    (
        '"field":"done"',
        '"field":"dUe"',
        "plugin post type task.board.Task meta dUe is not a camelCase field name of letters that is unique in any letter case",
    ),
)


# What else contradicts a post type that is hidden from visitors. The type has an archive and a contract of
# PostTypes.restSaved, so each plan changes in more than one place, and is wrong only in the one that the message names.
HIDDEN = ('"hasArchive":true', '"hasArchive":false,"hiddenFromVisitors":true')
SUPPORTS = '"supports":["title","editor","custom-fields"]'
HIDDEN_TAMPERING = (
    *(
        (
            (HIDDEN, (SUPPORTS, f'"supports":["title","{feature}","custom-fields"]')),
            "plugin post type task.board.Task is hidden from visitors but has an archive, comments or trackbacks",
        )
        for feature in ("comments", "trackbacks")
    ),
    (
        (HIDDEN, ('"namedType":false', '"namedSlug":true,"namedType":false')),
        "plugin post type task.board.Task is hidden from visitors but has a URL slug of its own",
    ),
    ((HIDDEN,), "plugin hook contract rest_after_insert_task_board_task is for a REST save of a post type that is not in the REST API"),
    (
        (
            HIDDEN,
            ("rest_after_insert_task_board_task", "rest_after_insert_post"),
            (
                '"editor":[]',
                '"editor":[{"endColumn":2,"endLine":39,"kind":"metaPanel","name":"task_board_task","sourcePath":"src/task/board/Site.hx",'
                '"startColumn":1,"startLine":9}]',
            ),
        ),
        "plugin editor entry metaPanel task_board_task is invalid or listed twice",
    ),
)


def reject_tampered_plans(cli: list[str], project: Path) -> int:
    """Build once per rewrite; each build must stop with its refusal and leave the published plugin as it was."""
    source_path = project / "src/task/board/Site.hx"
    tamper_path = project / "src/task/board/Tamper.hx"
    published = settings_lane.tree(project / "build")
    tamper_path.write_text(settings_lane.TAMPER_MACRO.replace("package greeting.settings;", "package task.board;"), encoding="utf-8")
    try:
        for changes, message in (*((((original, replacement),), message) for original, replacement, message in PLAN_TAMPERING), *HIDDEN_TAMPERING):
            build = "".join(f"@:build(task.board.Tamper.install('{original}', '{replacement}'))\n" for original, replacement in changes)
            source_path.write_text(SITE_SOURCE.replace("final class Site {", build + "final class Site {"), encoding="utf-8")
            result = subprocess.run([*cli, "build", "--project", str(project), "--json"], text=True, capture_output=True, check=False)
            diagnostics = [
                event["payload"]["diagnostic"] for event in map(json.loads, result.stdout.splitlines()) if event.get("event") == "diagnostic"
            ]
            require(
                result.returncode == 5 and [(item["code"], item["message"]) for item in diagnostics] == [("WPHX3301", message)],
                f"the plan with {changes} was not refused as expected:\n{result.stdout}\n{result.stderr}",
            )
            require(settings_lane.tree(project / "build") == published, f"the plan with {changes} changed the plugin")
    finally:
        tamper_path.unlink()
        source_path.write_text(SITE_SOURCE, encoding="utf-8")
    return len(PLAN_TAMPERING) + len(HIDDEN_TAMPERING)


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
    (source_root / "Task.hx").write_text(TASK_SOURCE, encoding="utf-8")
    (source_root / "Topic.hx").write_text(TOPIC_SOURCE, encoding="utf-8")
    (source_root / "Site.hx").write_text(HIDDEN_NAMES_SOURCE, encoding="utf-8")
    run([*cli, "check", "--project", str(project), "--json"])
    (source_root / "Site.hx").write_text(SITE_SOURCE, encoding="utf-8")
    (source_root / "Tasks.hx").write_text(TASKS_SOURCE, encoding="utf-8")
    (source_root / "TaskWrites.hx").write_text(TASK_WRITES_SOURCE, encoding="utf-8")
    (source_root / "Label.hx").write_text(LABEL_SOURCE, encoding="utf-8")
    (source_root / "BoardSettings.hx").write_text(BOARD_SETTINGS_SOURCE, encoding="utf-8")
    (source_root / "Drafts.hx").write_text(DRAFTS_SOURCE, encoding="utf-8")
    # wphx new plugin already wrote markup/import.hx.
    (source_root / "markup/DueList.hx").write_text(DUE_LIST_SOURCE, encoding="utf-8")
    (source_root / "markup/TaskLinks.hx").write_text(TASK_LINKS_SOURCE, encoding="utf-8")
    result = subprocess.run([*cli, "build", "--project", str(project), "--json"], text=True, capture_output=True, check=False)
    require(result.returncode == 0, f"wphx build failed ({result.returncode}):\n{result.stdout}\n{result.stderr}")
    events = [json.loads(line) for line in result.stdout.splitlines()]
    quality = next(event for event in events if event.get("stage") == "format-and-static-check" and event.get("event") == "stage-completed")
    require(quality["status"] == "passed", f"generated PHP quality gate did not pass: {quality!r}")
    plugin = project / "build/wordpress" / SLUG
    summary = json.loads((plugin.parent / ".wphx/plugin-plan.json").read_text(encoding="utf-8"))
    after_insert = [
        (hook["callback"]["methodName"], hook["postType"], hook["priority"], hook["acceptedArgs"])
        for hook in summary["hooks"]
        if hook["hook"] == "wp_after_insert_post"
    ]
    require(
        after_insert
        == [
            ("countAfterSave", POST_TYPE, 9, 2),
            ("noteAfterSave", POST_TYPE, 10, 3),
            ("notePostSave", "post", 10, 3),
            ("countAnySave", None, 9, 1),
        ]
        and all(hook["postType"] is None for hook in summary["hooks"] if hook["hook"] != "wp_after_insert_post"),
        f"the published plan summary shows the wp_after_insert_post registrations as {after_insert!r}",
    )
    # The generated PHP itself is checked by its reviewed copy and against
    # stand-ins in test-project-api.py; this lane checks what WordPress does with it.
    reject_tampered_plans(cli, project)
    return plugin


def rest(base_url: str, method: str, path: str, user: dict[str, object] | None, body: object = None, lane: str = "") -> tuple[int, object]:
    route, _, query = path.partition("?")
    url = base_url + "/?rest_route=" + urllib.parse.quote(route, safe="/") + ("&" + query if query else "")
    headers = {"Accept": "application/json", "X-Lane": lane}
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


def check_create_default(site, base_url: str, writer: dict[str, object]) -> int:
    """On a create, WP_REST_Posts_Controller inserts the post before it asks to write the meta."""
    title = "Draft with an estimate"
    require(site.php(PROBE, "tasks", title) == [], "the draft already exists before the request")
    body = {"title": title, "status": "draft", "meta": {"_task_board_estimate": 1}}
    answer = refusal(rest(base_url, "POST", f"/wp/v2/{POST_TYPE}", writer, body))
    require(answer == (403, CANNOT_UPDATE_ESTIMATE), f"creating a draft with the default estimate answered {answer!r}")

    # The error gives no post ID. Look up the draft in a separate WordPress request and distinguish a default from a row.
    tasks = site.php(PROBE, "tasks", title)
    require(
        len(tasks) == 1 and tasks[0]["status"] == "draft" and tasks[0]["author"] == writer["id"],
        f"expected one draft by the contributor after the refusal, found {tasks!r}",
    )
    estimate = site.php(PROBE, "stored", str(tasks[0]["id"]))["_task_board_estimate"]
    require(
        estimate["rows"] is None and type(estimate["reads"]) is int and estimate["reads"] == 1,
        f"the refused estimate should only read its default, got {estimate!r}",
    )
    return answer[0]


def page(port: int, path: str) -> tuple[int, str]:
    connection = http.client.HTTPConnection("127.0.0.1", port, timeout=30)
    connection.request("GET", path, headers={"Host": "wordpresshx.test"})
    response = connection.getresponse()
    content = response.read().decode("utf-8")
    connection.close()
    return response.status, content


# Text that a contributor sends for the due date, and what may come of it. The REST API and update_post_meta pass a
# string to the generated sanitize callback, which gives it to Tasks.cleanDue: the first 200 characters, trimmed.
# WordPress stores the result as it is (text that looks serialized is serialized once more, so it reads back as the same
# text), and the REST API returns it as it is, as JSON. Only the page writes it as HTML: esc_attr and esc_html turn < >
# and both quotes into references, and each & that does not start a reference already (_wp_specialchars does not encode
# twice); they keep control characters. (name, text, stored, HTML)
HOSTILE_TEXT = (
    (
        "markup",
        "\"><script>alert(1)</script><img src=x onerror='alert(2)'>",
        "\"><script>alert(1)</script><img src=x onerror='alert(2)'>",
        "&quot;&gt;&lt;script&gt;alert(1)&lt;/script&gt;&lt;img src=x onerror=&#039;alert(2)&#039;&gt;",
    ),
    ("control", "a\0<scr\0ipt>\x07\x1b[31m\x7f.", "a\0<scr\0ipt>\x07\x1b[31m\x7f.", "a\0&lt;scr\0ipt&gt;\x07\x1b[31m\x7f."),
    (
        "serialized",
        'O:8:"stdClass":1:{s:3:"due";s:1:"x";}',
        'O:8:"stdClass":1:{s:3:"due";s:1:"x";}',
        "O:8:&quot;stdClass&quot;:1:{s:3:&quot;due&quot;;s:1:&quot;x&quot;;}",
    ),
    # A reference that the user typed stays one, so the page shows it as a character, never as markup. No backslash is lost.
    ("reference", "&lt;b&gt; & a\\b\\\\c", "&lt;b&gt; & a\\b\\\\c", "&lt;b&gt; &amp; a\\b\\\\c"),
    # Characters of two bytes: the limit counts characters.
    ("long", "\u00e9" * 1_000_000, "\u00e9" * 200, "\u00e9" * 200),
)

# Text that other PHP code writes to a Bool and an Int. None is a form that WordPress stores for the type, so the default
# is stored: false as '0', and 1. PHP's own casts would read each as true, and as a number that is not 1. (The REST API
# refuses such text by the registered type before the plugin's code runs.)
HOSTILE_VALUES = tuple(
    (f"{field}-{name}", key, text, default)
    for field, key, default, texts in (
        ("done", "_task_board_done", "0", ("1<script>alert(1)</script>", "1\0", "b:1;", "1" * 1_000_000)),
        ("estimate", "_task_board_estimate", "1", ("5<script>alert(1)</script>", "5\0", "i:5;", "5" * 1_000_000)),
    )
    for name, text in zip(("markup", "control", "serialized", "long"), texts)
)

HOSTILE_CHECKS = sorted(
    [f"{path}-due-{name}" for path in ("rest", "php") for name, *_ in HOSTILE_TEXT] + [f"php-{name}" for name, *_ in HOSTILE_VALUES]
)


def brief(value: object) -> str:
    text = repr(value)
    return text if len(text) <= 600 else f"{text[:300]}... ({len(text)} characters)"


def hostile_failures(site, users: dict[str, dict[str, object]], scratch: Path) -> dict[str, str]:
    """Write each hostile text to the meta of a new draft; return what came of each one that was not handled as expected."""
    base_url = f"http://127.0.0.1:{site.port()}"
    collection = f"/wp/v2/{POST_TYPE}"
    writer = users["writer"]
    failures: dict[str, str] = {}
    drafts = []
    for name, text, kept, _html in HOSTILE_TEXT:
        status, created = rest(base_url, "POST", collection, writer, {"title": name, "status": "draft", "meta": {"_task_board_due": text}})
        require(status == 201, f"creating the draft {name} answered {status}: {brief(created)}")
        drafts.append(created["id"])
        # The block editor saves to this route, and sends back every meta value that it read.
        status, saved = rest(base_url, "POST", f"{collection}/{created['id']}", writer, {"title": f"{name} again", "meta": created["meta"]})
        if (created["meta"], status, saved.get("meta")) != (meta(kept, False, 1), 200, meta(kept, False, 1)):
            failures[f"rest-due-{name}"] = f"{brief(created['meta'])}, then {status} {brief(saved.get('meta'))}"
    # The probe writes each text to a draft of its own, after those above.
    writes = [("_task_board_due", text) for _name, text, _kept, _html in HOSTILE_TEXT] + [(key, text) for _name, key, text, _kept in HOSTILE_VALUES]
    cases = scratch / "hostile-meta.json"
    cases.write_text(json.dumps({"drafts": drafts, "writes": writes}), encoding="utf-8")
    site.copy(cases, "/opt/wordpresshx/hostile-meta.json")
    rows = site.php(PROBE, "hostile", str(writer["id"]), "/opt/wordpresshx/hostile-meta.json")
    due_checks = [(f"{path}-due-{name}", kept, html) for path in ("rest", "php") for name, _text, kept, html in HOSTILE_TEXT]
    expected_rows = [(name, kept) for name, kept, _html in due_checks] + [(f"php-{name}", kept) for name, _key, _text, kept in HOSTILE_VALUES]
    for (name, kept), row in zip(expected_rows, rows, strict=True):
        if row != kept:
            failures[name] = failures.get(name, "") + f" stored {brief(row)}"
    # The administrator's settings page lists the due date of every draft, the newest last.
    admin = settings_lane.Browser(site.port())
    admin.log_in(settings_lane.ADMIN)
    status, _location, html = admin.request("GET", f"/wp-admin/options-general.php?page={SLUG}")
    shown = re.search('<ul id="task-board-due">(.*?)</ul>', html, re.DOTALL)
    require(status == 200 and shown is not None, f"the settings page answered {status} without the due dates")
    items = re.findall("<li .*?</li>", shown.group(1), re.DOTALL)
    require(len(items) >= len(expected_rows), f"the settings page shows {len(items)} due dates")
    for (name, _kept, text), item in zip(due_checks, items[-len(expected_rows) :]):
        if item != f'<li title="{text}">{text}</li>':
            failures[name] = failures.get(name, "") + f" shown {brief(item)}"
    return failures


# (the end of the file's path, what the generated file has, what the weakened copy has there). Each text must be in the
# file once, so a changed generator cannot turn a weakening into nothing.
WEAKENINGS = (
    # The page prints the due date as it is.
    ("/7_DueList.php", re.escape("\\esc_attr( $date )"), "$date"),
    ("/7_DueList.php", re.escape("\\esc_html( $date )"), "$date"),
    # Posts.list unserializes the text it read.
    (
        "/_php/PhpTypedReads.php",
        r"(function text .*?\$value = )(\\get_metadata_raw\([^;]*\));",
        r"\1\\maybe_unserialize(\2);",
    ),
    # The due date is stored without its sanitize method, and the other two values with PHP's casts, the estimate also
    # without the check of what its method returned.
    ("/includes/PrivateBridge.php", r"\\wphx_internal\\[a-z0-9]+\\task\\board\\Tasks::cleanDue\( \$value \)", "$value"),
    ("/includes/PrivateBridge.php", re.escape("if ( true === $value || '1' === $value || 1 === $value ) {"), "if ( (bool) $value ) {"),
    (
        "/includes/PrivateBridge.php",
        r"if \( [^\n]*\) \{(\n\t\t\t\$sanitized = [^\n]*::cleanEstimate\( \(int\) \$value \);\n\t\t\t)if \( [^\n]*\) \{",
        r"if ( true ) {\1if ( true ) {",
    ),
)


def weakened_copy(plugin: Path, scratch: Path) -> Path:
    """The plugin without the protections that hostile_failures asks for."""
    copy = scratch / f"{SLUG}-weakened"
    shutil.copytree(plugin, copy)
    for name, original, weak in WEAKENINGS:
        files = [path for path in copy.rglob("*.php") if path.as_posix().endswith(name)]
        require(len(files) == 1, f"{len(files)} files end with {name}")
        content = files[0].read_text(encoding="utf-8")
        matches = len(re.findall(original, content, re.DOTALL))
        require(matches == 1, f"{name} holds {matches} of {original}")
        files[0].write_text(re.sub(original, weak, content, flags=re.DOTALL), encoding="utf-8")
    return copy


# The compiled writes, the check of a post's type and status that they share with the reads, and the hook adapters.
WRITES = "PhpTypedWrites.php"
READS = "PhpTypedReads.php"
ADAPTERS = "PrivateBridge.php"
TASK = f"/{SLUG}/v1/tasks"
PAGES = f"/{SLUG}/v1/pages"

# The writes that must change nothing: (what stops them, its check in the generated PHP as file, text and what a copy
# without it has there, the writes as user, path, body and what LANE_MU_PLUGIN does; HALF has those that the copy does not
# finish). {task} is a published task,
# {draft} a draft, {gone} a task in the trash, {first} and {second} published tasks, {post} a post and {page} a page of
# WordPress, all of them the contributor's own. Each write goes through on the copy.
REFUSED_WRITES = (
    (
        "no edit_post",
        (WRITES, r'\\current_user_can\("edit_post", \$post->id\)', "true"),
        (
            ("writer", TASK + "/{task}", {"title": "Mine"}, ""),
            ("other", TASK + "/{task}", {"slug": "mine"}, ""),
            ("subscriber", TASK + "/{task}", {"title": "Mine", "content": "Mine"}, ""),
            (None, TASK + "/{task}", {"content": "Nobody's"}, ""),
            ("writer", PAGES + "/{page}", {"title": "Mine"}, ""),
        ),
    ),
    (
        "no publish_post",
        (WRITES, r'\\current_user_can\("publish_post", \$post->id\)', "true"),
        (
            # A slug for a post that waits for review: WordPress would drop it without a word.
            ("writer", TASK + "/{draft}", {"status": "pending", "slug": "mine"}, ""),
            ("writer", TASK + "/{draft}", {"status": "private"}, ""),
        ),
    ),
    (
        "no assign_terms of the taxonomy",
        (WRITES, r'PhpTypedWrites::mayAll\(\\get_object_vars\(\$taxonomy\), "assign_terms"\)', "true"),
        (
            ("administrator", TASK + "/{task}", {"title": "Sorted", "topics": ""}, "own-capabilities"),
            ("editor", TASK + "/{task}", {"labels": ""}, "own-capabilities"),
        ),
    ),
    (
        "no assign_term for one of the terms",
        (WRITES, r'!\\current_user_can\("assign_term", \$term->id\)', "false"),
        (
            ("administrator", TASK + "/{task}", {"title": "Sorted", "topics": "reports quarterly"}, "one-term"),
            ("administrator", TASK, {"title": "Sorted", "topics": "reports quarterly"}, "one-term"),
        ),
    ),
    (
        "no capability for a field",
        (WRITES, r'!\\current_user_can\("edit_post_meta", \$postId, \$value->key\)', "false"),
        # The editor may write the title and the first two fields, and not the third: nothing is written.
        (("editor", TASK + "/{task}", {"title": "Longer", "due": "2030-01-01", "done": True, "estimate": 9}, ""),),
    ),
    (
        "no create_posts of the post type",
        (WRITES, r'!PhpTypedReads::typeAllows\(\$postType, "create_posts"\)', "false"),
        (
            ("subscriber", TASK, {"title": "Mine"}, ""),
            (None, TASK, {"title": "Nobody's"}, ""),
            ("administrator", TASK, {"title": "Mine"}, "own-capabilities"),
            ("subscriber", PAGES + "/0", {"title": "Mine"}, ""),
        ),
    ),
    (
        "no publish_posts for a new post",
        (WRITES, r'!PhpTypedReads::typeAllows\(\$postType, "publish_posts"\)', "false"),
        (
            ("writer", TASK, {"title": "Mine", "status": "publish"}, ""),
            ("writer", TASK, {"title": "Mine", "status": "private"}, ""),
            ("writer", TASK, {"title": "Mine", "status": "pending", "slug": "mine"}, ""),
        ),
    ),
    (
        "no edit_published_posts, for one that becomes published, with meta",
        (WRITES, r'PhpTypedReads::typeAllows\(\$postType, "edit_published_posts"\)', "true"),
        (
            ("administrator", TASK, {"title": "Half", "status": "publish", "due": "2030-01-01"}, "publish-only"),
            ("administrator", TASK + "/{draft}", {"status": "publish", "due": "2030-01-01"}, "publish-only"),
        ),
    ),
    (
        "no capability for a field of a new post",
        (WRITES, r"!\\current_user_can\(\$capability\)", "false"),
        (("editor", TASK, {"title": "Half", "due": "2030-01-01", "estimate": 9}, ""),),
    ),
    (
        "no delete_post",
        (WRITES, r'!\\current_user_can\("delete_post", \$postId\)', "false"),
        (
            ("writer", TASK + "/{first}", {"act": "trash"}, ""),
            ("writer", TASK + "/{second}", {"act": "delete"}, ""),
        ),
    ),
    (
        "no trash on the site",
        (WRITES, r"!\\boolval\(\\EMPTY_TRASH_DAYS\)", "false"),
        # WordPress would delete the task for good.
        (("administrator", TASK + "/{task}", {"act": "trash"}, "no-trash"),),
    ),
    (
        "another post type",
        (READS, r' \|\| \(\$postTypes->indexOf\(PhpPosts::text\(PhpPosts::field\(\$fields, "post_type"\)\)\) < 0\)', ""),
        (
            ("administrator", TASK + "/{post}/unchecked", {"due": "2030-01-01"}, ""),
            ("administrator", TASK + "/{post}/unchecked", {"act": "delete"}, ""),
        ),
    ),
    (
        "in the trash",
        (READS, r" \|\| \(\$status === null\)", ""),
        (
            ("administrator", TASK + "/{gone}/unchecked", {"due": "2030-01-01"}, ""),
            ("administrator", TASK + "/{gone}/unchecked", {"act": "delete"}, ""),
        ),
    ),
    (
        "a term that does not exist",
        (WRITES, r"if \(\$term === null\) \{[^;]*;\s*return PostRefusal::NoSuchTerm\([^;]*;", "if ($term === null) { continue;"),
        (("administrator", TASK + "/{draft}", {"title": "Sorted", "topics": "reports nowhere"}, ""),),
    ),
    (
        "a scheduled post without a date",
        # WordPress would publish it at once.
        (WRITES, r"PhpTypedWrites::writable\(\$status\)", "true"),
        (
            ("administrator", TASK, {"title": "Later", "status": "future"}, ""),
            ("administrator", TASK + "/{draft}/unchecked", {"status": "future"}, ""),
        ),
    ),
)
# What the copy answers for a write that it starts and does not finish, by the title or the act: the new post is there and
# the field is not, or the task is gone where the trash was asked for.
HALF = {("no edit_published_posts, for one that becomes published, with meta", TASK), ("no capability for a field of a new post", TASK), ("no trash on the site", TASK + "/{task}")}


# Why each is refused: a missing right, or what the write itself has wrong. A checked write says "not allowed" of a post that
# is not there, too; the others below run for nobody.
REASONS = {
    "no trash on the site": "NoTrash",
    "another post type": "NoSuchPost",
    "in the trash": "NoSuchPost",
    "a term that does not exist": "NoSuchTerm(nowhere,task_board_topic)",
    "a scheduled post without a date": "MissingDate",
}


def expected_without(name: str, where: str, body: dict[str, object]) -> str:
    # The next check stops this one: the time of a draft without a date is not to come (DatePassed, not MissingDate).
    if body.get("status") == "future" and where != TASK:
        return "refused"
    # WordPress publishes a scheduled post without a date at once, and leaves out the slug of a pending post by a user who
    # may not publish.
    if (name, where) in HALF or body.get("status") == "future" or (body.get("status") == "pending" and "slug" in body):
        return "failed"
    return "removed" if "act" in body else "created" if where in (TASK, PAGES + "/0") else "updated"


# A text whose quotes and backslashes must not change, and content that WordPress lets only some users write.
QUOTED = "O'Brien \\ \"24\" O:8:\"stdClass\":1:{s:1:\"a\";s:1:\"b\";} \u65e5\u672c \U0001f600"
MARKUP = "<p onclick=\"x()\">a\\b 'c'</p><iframe src=\"https://example.org\"></iframe><script>alert(1)</script>"
# The same content for a user without unfiltered_html, and for none (wp_filter_post_kses in WordPress 7.0).
FILTERED = "<p>a\\b 'c'</p>alert(1)"


def check_writes(site, users: dict[str, dict[str, object]], plugin: Path, scratch: Path) -> dict[str, object]:
    """The writes of Posts in WordPress: what is stored, who may write, and each refusal on a copy without its check."""
    base_url = f"http://127.0.0.1:{site.port()}"
    collection = f"/wp/v2/{POST_TYPE}"
    admin, editor, writer = users["administrator"], users["editor"], users["writer"]

    def ask(user: dict[str, object] | None, path: str, body: dict[str, object], lane: str = "") -> dict[str, object]:
        status, answer = rest(base_url, "POST", path, user, body, lane)
        require(status == 200, f"{path} answered {brief(body)} with {status}: {brief(answer)}")
        return answer

    def expect(answer: dict[str, object], **wanted: object) -> dict[str, object]:
        got = {name: answer[name] for name in wanted}
        require(got == wanted, f"a write answered {brief(answer)}, not {brief(wanted)}")
        return answer

    def stored(post: int, path: str = collection) -> dict[str, object] | None:
        """What core's REST API has for the post, as an administrator edits it; None once it is gone."""
        status, shown = rest(base_url, "GET", f"{path}/{post}?context=edit", admin)
        require(status in (200, 404), f"reading {post} answered {status}: {brief(shown)}")
        if status == 404:
            return None
        return {
            "status": shown["status"], "slug": shown["slug"], "title": shown["title"]["raw"], "content": shown["content"]["raw"],
            "topics": len(shown.get(TOPIC, ())), "meta": shown["meta"] if path == collection else None,
        }  # fmt: skip

    # Create: every field, and the callback of PostTypes.afterSave, once, sees the terms and the meta.
    first = ask(admin, TASK, {
        "title": QUOTED, "content": MARKUP, "slug": "written", "status": "publish", "topics": "reports quarterly", "labels": "",
        "due": "  2027-05-05 ", "done": True, "estimate": 2147483647,
    })  # fmt: skip
    expect(
        first, result="created", status="publish", title=QUOTED, slug="written", due="2027-05-05", done=True, estimate=2147483647, cleanings=1,
        note="; after 1, update false, due 20270505, topics 2",
    )  # fmt: skip
    task = first["id"]
    everything = {
        "status": "publish", "slug": "written", "title": QUOTED, "content": MARKUP, "topics": 2, "meta": meta("2027-05-05", True, 2147483647),
    }  # fmt: skip
    require(stored(task) == everything, f"the new task is {stored(task)!r}")
    # A contributor's draft, the slug that WordPress makes unique, and content as WordPress filters it for this user.
    second = expect(ask(writer, TASK, {"title": QUOTED, "content": MARKUP}), result="created", status="draft", title=QUOTED, slug="")
    require(stored(second["id"])["content"] == FILTERED, f"a contributor's content is {stored(second['id'])!r}")
    third = expect(ask(editor, TASK, {"title": "Third", "slug": "written", "status": "publish"}), result="created", slug="written-2")
    # Nobody's, as in a cron job: only the function that says so writes, and WordPress filters its content too.
    fourth = expect(ask(None, f"{TASK}/unchecked", {"title": "Fourth", "content": MARKUP, "status": "private"}), result="created", status="private")
    require(stored(fourth["id"])["content"] == FILTERED, f"nobody's content is {stored(fourth['id'])!r}")

    # Update: one field each time; the others stay.
    path = f"{TASK}/{task}"
    for body, wanted, changed in (
        ({"title": "New \\'title\\'"}, {"title": "New \\'title\\'", "note": "; after 1, update true, due 20270505, topics 2"}, {}),
        ({"content": "a\\\\b"}, {}, {"content": "a\\\\b"}),
        ({"slug": "moved"}, {"slug": "moved"}, {}),
        ({"status": "draft"}, {"status": "draft"}, {}),
        ({"status": "pending"}, {"status": "pending"}, {}),
        ({"status": "publish"}, {"status": "publish"}, {}),
        # Terms and meta are no save of the post: no callback runs.
        ({"topics": "reports"}, {"note": ""}, {"topics": 1}),
        ({"topics": ""}, {"note": ""}, {"topics": 0}),
        ({"due": "", "estimate": -2147483648}, {"due": "", "estimate": -2147483648, "cleanings": 1, "note": ""}, {"meta": meta("", True, -2147483648)}),
    ):
        # The same write again: nothing changes, and it is no failure.
        for again in range(2):
            expect(ask(admin, path, body), result="updated", **(wanted if again == 0 else {}))
        everything |= {name: value for name, value in wanted.items() if name in everything} | changed
        require(stored(task) == everything, f"after {body!r} the task is {stored(task)!r}, not {everything!r}")
    for text, kept in [(text, kept) for _name, text, kept, _html in HOSTILE_TEXT] + [(QUOTED, QUOTED)]:
        expect(ask(editor, path, {"due": text}), result="updated", due=kept, cleanings=1)
        require(stored(task)["meta"]["_task_board_due"] == kept, f"the write of {brief(text)} stored {brief(stored(task))}")
    # A save for a user without unfiltered_html filters what an administrator wrote before, as each save in WordPress does.
    expect(ask(admin, path, {"content": MARKUP}), result="updated")
    expect(ask(None, f"{path}/unchecked", {"title": "Nobody's"}), result="updated", title="Nobody's")
    require(stored(task)["content"] == FILTERED, f"nobody's save left {stored(task)!r}")

    # A write that stops halfway: another plugin loses the meta. The post is there, and the answer is no success.
    half = expect(ask(admin, TASK, {"title": "Half", "topics": "reports", "due": "2027-05-05"}, "lost-meta"), result="failed", note="wordpresshx_meta", title="Half", due="")
    require(half["id"] > 0 and stored(half["id"])["topics"] == 1, f"half a task is {half!r}")
    expect(ask(admin, f"{TASK}/{half['id']}", {"title": "Half again", "due": "2027-05-05"}, "lost-meta"), result="failed", note="wordpresshx_meta")
    require(stored(half["id"])["title"] == "Half again", "the title before the meta was not written")

    # A page without any text, where pages have an excerpt: WordPress stores nothing, and the author can tell it from a database error.
    pages = "/wp/v2/pages?context=edit&status=any&per_page=100&_fields=id,title.raw,modified"
    bare = expect(ask(admin, f"{PAGES}/0", {"title": "Bare", "status": "publish"}, "excerpts"), result="created")["id"]
    before = rest(base_url, "GET", pages, admin)
    for page in (0, bare):
        expect(ask(admin, f"{PAGES}/{page}", {"title": "", "status": "publish"}, "excerpts"), result="refused", note="EmptyPost")
        expect(ask(users["subscriber"], f"{PAGES}/{page}", {"title": ""}, "excerpts"), result="refused", note="NotAllowed")
    require(rest(base_url, "GET", pages, admin) == before and len(before[1]) > 0, "a page without any text changed something")
    expect(ask(admin, f"{PAGES}/{bare}", {"act": "delete"}), result="removed")

    # WordPress's own pages: a change of one is a revision of it.
    about = expect(ask(editor, f"{PAGES}/0", {"title": QUOTED, "content": "<p>a</p>", "status": "publish"}), result="created", note="page", title=QUOTED)
    expect(ask(editor, f"{PAGES}/{about['id']}", {"title": "About"}), result="updated", title="About", slug=about["slug"])
    # The template of another theme stays as it is, and does not stop the save, as it does when WordPress is given it again.
    old = (admin, f"{PAGES}/{about['id']}", {"title": "About"}, "old-template")
    expect(ask(*old), result="updated")
    status, revisions = rest(base_url, "GET", f"/wp/v2/pages/{about['id']}/revisions", admin)
    require(status == 200 and [row["title"]["rendered"] for row in revisions] == ["About"], f"the page has the revisions {brief(revisions)}")
    expect(ask(admin, f"{PAGES}/{about['id']}", {"act": "delete"}), result="removed")
    require(stored(about["id"], "/wp/v2/pages") is None, "the page is still there")

    # WordPress leaves out the slug of a post that waits for review when the user may not publish, also one that it had.
    slugged = expect(ask(admin, TASK, {"title": "Slugged", "slug": "slugged", "status": "publish"}), result="created", slug="slugged")["id"]
    expect(ask(None, f"{TASK}/{slugged}/unchecked", {"status": "pending"}), result="updated", status="pending", slug="")
    expect(ask(admin, f"{TASK}/{slugged}", {"act": "delete"}), result="removed")

    # The trash keeps the task; a second time there is nothing to move. Deleting removes it for good.
    trashed = third["id"]
    expect(ask(editor, f"{TASK}/{trashed}", {"act": "trash"}), result="removed")
    require(stored(trashed)["status"] == "trash", f"the trashed task is {stored(trashed)!r}")
    expect(ask(None, f"{TASK}/{trashed}/unchecked", {"act": "trash"}), result="refused")
    for post, user, suffix in ((second["id"], writer, ""), (fourth["id"], None, "/unchecked"), (half["id"], admin, "")):
        expect(ask(user, f"{TASK}/{post}{suffix}", {"act": "delete"}), result="removed")
        require(stored(post) is None, f"the deleted task {post} is still there")

    # What the writes below must not change.
    posts = {"gone": trashed}
    for name in ("task", "draft", "first", "second"):
        # The contributor writes a draft, and an administrator publishes it.
        posts[name] = expect(ask(writer, TASK, {"title": name}), result="created")["id"]
        if name != "draft":
            expect(ask(admin, f"{TASK}/{posts[name]}", {"status": "publish"}), result="updated")
    for name, where in (("post", "/wp/v2/posts"), ("page", "/wp/v2/pages")):
        status, created = rest(base_url, "POST", where, admin, {"title": name, "status": "publish", "author": writer["id"]})
        require(status == 201, f"creating {name} answered {status}: {created!r}")
        posts[name] = created["id"]

    def content() -> object:
        return site.php(PROBE, "content")

    def answers(writes) -> list[str]:
        return [ask(user and users[user], where.format(**posts), body, lane)["result"] for user, where, body, lane in writes]

    before = content()
    for name, _check, writes in REFUSED_WRITES:
        refused = [ask(user and users[user], where.format(**posts), body, lane) for user, where, body, lane in writes]
        got = [(answer["result"], answer["note"]) for answer in refused]
        require(got == [("refused", REASONS.get(name, "NotAllowed"))] * len(writes), f"{name}: the writes answered {got}")
    # Which terms exist is only for a user who may set them, and the slug in the answer has none of the HTML that a request had.
    for user, topics, lane, reason in (
        ("subscriber", "nowhere", "", "NotAllowed"),
        (None, "reports", "", "NotAllowed"),
        # Who may change the task, and not its topics.
        ("administrator", "nowhere", "own-capabilities", "NotAllowed"),
        ("administrator", "<script>alert(1)</script>&\"'", "", "NoSuchTerm(alert1,task_board_topic)"),
    ):
        expect(ask(user and users[user], f"{TASK}/{posts['task']}", {"topics": topics}, lane), result="refused", note=reason)
    require(content() == before, "a refused write changed something")

    def without(file: str, check: str, weaker: str, times: int, use) -> object:
        return content_reads.without(site, plugin, scratch, file, check, weaker, times, use)

    for name, (file, check, weaker), writes in REFUSED_WRITES:
        through = without(file, check, weaker, 1, lambda: answers(writes))
        wanted = [expected_without(name, where, body) for _user, where, body, _lane in writes]
        require(through == wanted, f"without the check for {name}, the writes answered {through}, not {wanted}")

    status, old_page = rest(base_url, "POST", "/wp/v2/pages", admin, {"title": "Old", "status": "publish"})
    kept = without(WRITES, r'\$post\["page_template"\] = [^;]*;', "", 1, lambda: ask(admin, f"{PAGES}/{old_page['id']}", {"title": "New"}, "old-template"))
    require(status == 201 and (kept["result"], kept["note"]) == ("failed", "invalid_page_template"), f"with the stored template, the write answered {kept!r}")

    # The text is slashed once: without that, WordPress takes the backslashes away.
    unslashed = without(WRITES, r"\\wp_slash\(\$title\)", "$title", 1, lambda: ask(admin, path, {"title": QUOTED}))
    require(unslashed["title"] == QUOTED.replace("\\", ""), f"an unslashed title is stored as {unslashed!r}")

    # A callback of PostTypes.afterSave that creates a task and saves this one runs once, for the save that WordPress
    # called it for. On a copy whose adapter does not skip the calls that come meanwhile, it runs up to its own limit.
    def finish() -> str:
        status, finished = rest(base_url, "POST", collection, admin, {"title": "Finish on save", "status": "publish"})
        require(status == 201 and finished["meta"]["_task_board_done"] is True, f"a write in afterSave answered {status}: {finished!r}")
        return re.search("; finished [^)]*", finished["title"]["rendered"]).group()

    require(finish() == "; finished 1", "a callback ran for a save that it made itself")
    looped = without(ADAPTERS, r"if \( self::\$saving_note_after_save \) \{", "if ( false ) {", 1, finish)
    require(looped == "; finished 4", f"without the check for its own saves, a callback gave {looped}")
    return {"refusedWithout": [name for name, *_ in REFUSED_WRITES]}


def activate(site, plugin: str, bootstrap: str = BOOTSTRAP) -> None:
    activation = site.php("/opt/wordpresshx/activate-plugin.php", plugin, bootstrap)
    require(
        activation.get("active") is True and activation.get("booted") is True and activation.get("error") is None
        and activation.get("outputBytes") == 0,
        f"{plugin} did not activate cleanly: {activation!r}",
    )


def check_reads(site, users: dict[str, dict[str, object]], plugin: Path, scratch: Path) -> dict[str, object]:
    """The reads for code without a user, and of content, on a second plugin (plugin-content-reads.py)."""
    site.copy(plugin, f"/var/www/html/wp-content/plugins/{content_reads.SLUG}")
    mu_plugin = scratch / "wordpresshx-content-reads.php"
    mu_plugin.write_text(content_reads.MU_PLUGIN, encoding="utf-8")
    site.copy(mu_plugin, "/var/www/html/wp-content/mu-plugins/wordpresshx-content-reads.php")
    activate(site, f"{content_reads.SLUG}/{content_reads.SLUG}.php", "Recipe\\Box\\Bootstrap")
    browser = settings_lane.Browser(site.port())
    browser.log_in(settings_lane.ADMIN)
    return content_reads.check(site, plugin, scratch, users, rest, browser)


def check_fields(site, users: dict[str, dict[str, object]], plugin: Path, scratch: Path) -> dict[str, object]:
    """The fields of a write that only some plugins need, on a third plugin (plugin-content-fields.py)."""
    site.copy(plugin, f"/var/www/html/wp-content/plugins/{content_fields.SLUG}")
    mu_plugin = scratch / "wordpresshx-content-fields.php"
    mu_plugin.write_text(content_fields.MU_PLUGIN, encoding="utf-8")
    site.copy(mu_plugin, "/var/www/html/wp-content/mu-plugins/wordpresshx-content-fields.php")
    activate(site, f"{content_fields.SLUG}/{content_fields.SLUG}.php", "Notice\\Board\\Bootstrap")
    return content_fields.check(site, plugin, scratch, users, rest, lambda: site.php(PROBE, "content"), content_reads.without)


def check_hidden(site, users: dict[str, dict[str, object]], plugin: Path, scratch: Path) -> dict[str, object]:
    """A post type that is hidden from visitors, on a fourth plugin (plugin-content-hidden.py)."""
    site.copy(plugin, f"/var/www/html/wp-content/plugins/{content_hidden.SLUG}")
    mu_plugin = scratch / "wordpresshx-content-hidden.php"
    mu_plugin.write_text(content_hidden.MU_PLUGIN, encoding="utf-8")
    site.copy(mu_plugin, "/var/www/html/wp-content/mu-plugins/wordpresshx-content-hidden.php")
    activate(site, f"{content_hidden.SLUG}/{content_hidden.SLUG}.php", "Front\\Desk\\Bootstrap")
    new_browser = lambda: settings_lane.Browser(site.port())  # noqa: E731
    return content_hidden.check(site, plugin, scratch, users, rest, new_browser, settings_lane.ADMIN, content_reads.without)


def exercise(site, plugin: Path, reads_plugin: Path, fields_plugin: Path, hidden_plugin: Path, scratch: Path) -> dict[str, object]:
    install = site.php("/opt/wordpresshx/install.php")
    require(install == {"freshInstall": True, "installed": True, "seed": "sdk-090"}, f"unexpected install: {install!r}")
    site.copy(plugin, f"/var/www/html/wp-content/plugins/{SLUG}")
    site.copy(ROOT / "compiler/wordpress/runtime/activate-plugin.php", "/opt/wordpresshx/activate-plugin.php")
    site.copy(ROOT / "scripts/scaffold/plugin-content-wordpress.php", PROBE)
    mu_plugin = scratch / "wordpresshx-content-lane.php"
    mu_plugin.write_text(LANE_MU_PLUGIN, encoding="utf-8")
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
    require(
        before == {"permalinkStructure": "/%postname%/", "stored": True, "task": [], "topic": [], "label": []},
        f"unexpected rules before activation: {before!r}",
    )
    activate(site, PLUGIN)
    registered = site.php(PROBE, "registered", BRIDGE)
    require(registered == EXPECTED_REGISTERED, "unexpected registration:\n" + json.dumps(registered, indent=2))
    # The activation flush wrote the URLs of the post type and of the terms into the stored rules.
    rules = site.php(PROBE, "rules")
    for prefix, expected_rules in EXPECTED_RULES.items():
        for pattern, query in expected_rules.items():
            require(rules[prefix].get(pattern) == query, f"the stored rules lack {pattern} => {query}: {rules!r}")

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
    status, topic_type = rest(base_url, "GET", f"/wp/v2/taxonomies/{TOPIC}", None)
    require(
        status == 200
        and (topic_type["slug"], topic_type["rest_base"], topic_type["name"], topic_type["hierarchical"], topic_type["types"])
        == (TOPIC, TOPIC, "Topics", True, [POST_TYPE, "post"]),
        f"the REST API does not describe the taxonomy: {status} {topic_type!r}",
    )

    # Terms: a topic needs manage_categories (edit_terms), a label edit_posts (assign_terms).
    topics, labels = f"/wp/v2/{TOPIC}", f"/wp/v2/{LABEL}"
    observed: dict[str, object] = {}
    for name, user, collection_path, expected in (
        ("writerTopic", users["writer"], topics, (403, CANNOT_CREATE_TERM)),
        ("visitorTopic", None, topics, (401, CANNOT_CREATE_TERM)),
        ("subscriberLabel", users["subscriber"], labels, (403, CANNOT_CREATE_TERM)),
        ("visitorLabel", None, labels, (401, CANNOT_CREATE_TERM)),
    ):
        answer = refusal(rest(base_url, "POST", collection_path, user, {"name": "Refused"}))
        require(answer == expected, f"{name}: expected {expected!r}, got {answer!r}")
        observed[name] = answer[0]
    status, reports = rest(base_url, "POST", topics, users["editor"], {"name": "Reports"})
    require(
        status == 201 and (reports["name"], reports["slug"], reports["parent"], reports["taxonomy"]) == ("Reports", "reports", 0, TOPIC),
        f"the editor's topic answered {status}: {reports!r}",
    )
    status, quarterly = rest(base_url, "POST", topics, users["editor"], {"name": "Quarterly", "parent": reports["id"]})
    require(status == 201 and quarterly["parent"] == reports["id"], f"the child topic answered {status}: {quarterly!r}")
    status, urgent = rest(base_url, "POST", labels, users["writer"], {"name": "Urgent"})
    require(
        status == 201 and (urgent["name"], urgent["slug"], urgent["taxonomy"]) == ("Urgent", "urgent", LABEL),
        f"the contributor's label answered {status}: {urgent!r}",
    )
    observed.update({"editorTopic": 201, "writerLabel": 201})
    # No term was created by a refused request.
    status, all_topics = rest(base_url, "GET", topics, None)
    require(status == 200 and sorted(term["name"] for term in all_topics) == ["Quarterly", "Reports"], f"the topics differ: {all_topics!r}")
    status, all_labels = rest(base_url, "GET", labels, None)
    require(status == 200 and [term["name"] for term in all_labels] == ["Urgent"], f"the labels differ: {all_labels!r}")

    collection = f"/wp/v2/{POST_TYPE}"
    observed["writerCreateDefault"] = check_create_default(site, base_url, users["writer"])
    # A contributor creates a draft with two meta values and a term of each taxonomy; the Haxe
    # method trims the due date, and estimate reads its default. The answer's title shows the one
    # save of this request, which the callback on save_post_task_board_task counted.
    status, created = rest(
        base_url,
        "POST",
        collection,
        users["writer"],
        {
            "title": "Write the report",
            "status": "draft",
            "meta": {"_task_board_due": "  2026-12-31 ", "_task_board_done": True},
            TOPIC: [quarterly["id"]],
            LABEL: [urgent["id"]],
        },
    )
    require(
        status == 201
        and created["meta"] == meta("2026-12-31", True, 1)
        and (created[TOPIC], created[LABEL]) == ([quarterly["id"]], [urgent["id"]])
        # save_post_<type> runs before the REST API writes the meta, rest_after_insert_<type> after it,
        # and after the terms, and wp_after_insert_post once, after both.
        and created["title"]["rendered"]
        == "Write the report (saved 1, update false, due none; rest create true, due 20261231, topics 1; after 1, update false, due "
        "20261231, topics 1)",
        f"create answered {status}: {created!r}",
    )
    task = f"{collection}/{created['id']}"
    status, read = rest(base_url, "GET", task, users["administrator"])
    require(
        status == 200 and (read[TOPIC], read[LABEL], read["title"]["rendered"]) == ([quarterly["id"]], [urgent["id"]], "Write the report"),
        f"the task's terms read back as {read!r}",
    )
    # Core's posts have the topics, not the labels, and no callback of the task's save actions: wp_after_insert_post
    # runs the post's callback, and not the task's.
    status, post = rest(base_url, "POST", "/wp/v2/posts", users["editor"], {"title": "Quarterly numbers", "status": "publish", TOPIC: [reports["id"]]})
    require(
        status == 201
        and post[TOPIC] == [reports["id"]]
        and LABEL not in post
        and post["title"]["rendered"] == "Quarterly numbers (post update false, task after-saves 0, any saves 1)",
        f"the post with a topic answered {status}: {post!r}",
    )
    # An update of a post saves a revision first, on wp_after_insert_post itself (wp_save_post_revision_on_insert at
    # priority 9), which fires the action again for the revision: the callback of every post type runs twice, and the
    # post's callback once.
    status, revised = rest(base_url, "POST", f"/wp/v2/posts/{post['id']}", users["editor"], {"title": "Quarterly numbers, revised"})
    revisions_status, revisions = rest(base_url, "GET", f"/wp/v2/posts/{post['id']}/revisions", users["editor"])
    require(
        status == 200
        and revised["title"]["rendered"] == "Quarterly numbers, revised (post update true, task after-saves 0, any saves 2)"
        and revisions_status == 200
        and [revision["title"]["rendered"] for revision in revisions] == ["Quarterly numbers, revised"],
        f"the post's update answered {status}: {revised!r}, revisions {revisions_status}: {revisions!r}",
    )
    observed.update({"created": 201, "post": 201})
    # A value needs edit_post on the post and, for estimate, manage_options.
    cases = [
        ("writerEstimate", users["writer"], {"_task_board_estimate": 3}, (403, CANNOT_UPDATE_ESTIMATE)),
        ("otherWriter", users["other"], {"_task_board_done": False}, (403, CANNOT_EDIT_POST)),
        ("subscriber", users["subscriber"], {"_task_board_done": False}, (403, CANNOT_EDIT_POST)),
        ("visitor", None, {"_task_board_done": False}, (401, CANNOT_EDIT_POST)),
        ("editorEstimate", users["editor"], {"_task_board_estimate": 3}, (403, CANNOT_UPDATE_ESTIMATE)),
        # null deletes, and deleting asks the same auth callback (delete_post_meta).
        ("editorEstimateDelete", users["editor"], {"_task_board_estimate": None}, (403, CANNOT_DELETE_ESTIMATE)),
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
    # The task stores no estimate, so it reads the default, 1. The REST API
    # skips the auth check only for a value equal to a stored row; the
    # plugin's rest_pre_insert_<type> filter also leaves out of the update a
    # value equal to what a post without a row reads, for a user who may not
    # write it. So a user without manage_options may send the estimate they
    # read, as the block editor sends every meta value of the post, and
    # nothing is stored for it.
    for name, user, values in (
        ("editorEstimateDefault", users["editor"], {"_task_board_estimate": 1}),
        # The REST API reads "1" as the integer 1.
        ("editorEstimateDefaultText", users["editor"], {"_task_board_estimate": "1"}),
        ("writerEstimateDefault", users["writer"], {"_task_board_estimate": 1}),
        # Every meta value as the editor reads it; due and done equal their stored rows.
        ("editorEveryValue", users["editor"], meta("2026-12-31", True, 1)),
    ):
        status, unchanged = rest(base_url, "POST", task, user, {"meta": values})
        require(status == 200 and unchanged["meta"] == meta("2026-12-31", True, 1), f"{name} answered {status}: {unchanged!r}")
        observed[name] = status
    stored_values = site.php(PROBE, "stored", str(created["id"]))
    require(
        stored_values
        == {
            "_task_board_due": {"rows": ["2026-12-31"], "reads": "2026-12-31"},
            "_task_board_done": {"rows": ["1"], "reads": "1"},
            "_task_board_estimate": {"rows": None, "reads": 1},
        },
        f"an unchanged estimate was stored: {stored_values!r}",
    )
    status, edited = rest(base_url, "POST", task, users["editor"], {"meta": {"_task_board_done": False, "_task_board_due": "2027-01-02"}})
    require(status == 200 and edited["meta"] == meta("2027-01-02", False, 1), f"the editor's write answered {status}: {edited!r}")
    # An update: save_post_<type> sees the stored due date, rest_after_insert_<type> and wp_after_insert_post the one
    # the request wrote.
    require(
        edited["title"]["rendered"]
        == "Write the report (saved 1, update true, due 20261231; rest create false, due 20270102, topics 1; after 1, update true, due "
        "20270102, topics 1)",
        f"the editor's write showed the save callbacks as {edited['title']['rendered']!r}",
    )
    # What the block editor sends for a change of done: every meta value of the
    # task, the estimate at the default it shows. The change is stored; the
    # estimate is not.
    status, toggled = rest(base_url, "POST", task, users["editor"], {"meta": meta("2027-01-02", True, 1)})
    stored_values = site.php(PROBE, "stored", str(created["id"]))
    require(
        status == 200
        and toggled["meta"] == meta("2027-01-02", True, 1)
        and stored_values["_task_board_done"] == {"rows": ["1"], "reads": "1"}
        and stored_values["_task_board_estimate"] == {"rows": None, "reads": 1},
        f"editorChangeWithDefault answered {status}: {toggled!r}, stored {stored_values!r}",
    )
    observed["editorChangeWithDefault"] = 200
    status, estimated = rest(base_url, "POST", task, users["administrator"], {"meta": {"_task_board_estimate": 5}})
    require(status == 200 and estimated["meta"]["_task_board_estimate"] == 5, f"the administrator's write answered {status}: {estimated!r}")
    # Over a stored row the REST API's own rule decides: the stored value is
    # not a write, and any other value is one, also the default that the
    # editor read before the administrator's write.
    answer = refusal(rest(base_url, "POST", task, users["editor"], {"meta": {"_task_board_estimate": 1}}))
    require(answer == (403, CANNOT_UPDATE_ESTIMATE), f"editorEstimateStale: expected 403, got {answer!r}")
    status, same = rest(base_url, "POST", task, users["editor"], {"meta": {"_task_board_estimate": 5}})
    require(status == 200 and same["meta"]["_task_board_estimate"] == 5, f"editorEstimateStored answered {status}: {same!r}")
    observed.update({"editorEstimateStale": 403, "editorEstimateStored": 200})
    # null deletes the row: the default reads again. WordPress first checks the
    # stored value against the schema, which accepts the stored false, '0'.
    status, reset = rest(base_url, "POST", task, users["administrator"], {"meta": {"_task_board_estimate": None, "_task_board_done": None}})
    require(status == 200 and reset["meta"] == meta("2027-01-02", False, 1), f"the reset answered {status}: {reset!r}")
    # A user who may write the estimate stores what they send, also the default.
    status, kept = rest(base_url, "POST", task, users["administrator"], {"meta": {"_task_board_estimate": 1}})
    stored_values = site.php(PROBE, "stored", str(created["id"]))
    require(
        status == 200 and kept["meta"]["_task_board_estimate"] == 1 and stored_values["_task_board_estimate"] == {"rows": ["1"], "reads": "1"},
        f"the administrator's default answered {status}: {kept!r}, stored {stored_values!r}",
    )
    observed["administratorDefault"] = 200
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
    # The term archives list the published posts and tasks with the term.
    status, html = page(site.port(), "/topic/reports/")
    require(status == 200 and "Quarterly numbers" in html, f"the topic's archive answered {status}")
    status, html = page(site.port(), "/label/urgent/")
    require(status == 200 and "Write the report" in html, f"the label's archive answered {status}")

    # The admin footer's typed links, as an administrator sees them, and the screens they open.
    admin = settings_lane.Browser(site.port())
    admin.log_in(settings_lane.ADMIN)
    status, _location, html = admin.request("GET", "/wp-admin/")
    require(status == 200 and TASK_LINKS in html, f"the Dashboard answered {status} without the footer's task links")
    status, _location, html = admin.request("GET", f"/wp-admin/edit.php?post_type={POST_TYPE}")
    # Each list screen that a footer link opens, with WordPress's own Add New button on it (wp-admin/edit.php), which
    # links where PostTypes.newUrl does, and the Add New screen that the footer's other link opens.
    for list_path, new_path, heading, singular in (
        (f"edit.php?post_type={POST_TYPE}", f"post-new.php?post_type={POST_TYPE}", "Tasks", "Task"),
        ("edit.php", "post-new.php", "Posts", "Post"),
        ("edit.php?post_type=page", "post-new.php?post_type=page", "Pages", "Page"),
    ):
        status, _location, html = admin.request("GET", "/wp-admin/" + list_path)
        heading_at = html.find("wp-heading-inline")
        require(
            status == 200
            and f'<h1 class="wp-heading-inline">\n{heading}</h1>' in html
            and f'<a href="{ADMIN_URL}{new_path}" class="page-title-action">' in html,
            f"the footer's {list_path} link answered {status} without its list: {html[heading_at - 100 : heading_at + 250]!r}",
        )
        if heading == "Tasks":
            require("Write the report" in html, "the task list does not list the task")
        status, _location, html = admin.request("GET", "/wp-admin/" + new_path)
        title = html.find("<title>")
        require(
            status == 200 and f"<title>Add {singular} &lsaquo; WordPressHx SDK Harness &#8212; WordPress</title>" in html,
            f"the footer's {new_path} link answered {status} without the screen that adds one: {html[title : title + 200]!r}",
        )

    # A save from PHP: save_post_<type> and wp_after_insert_post run, with the meta that wp_insert_post wrote
    # before them, and rest_after_insert_<type> does not. Add New's auto-draft is a create, which Posts.find does not
    # read. A core post saved from PHP runs the post's callback and not the task's.
    saved = site.php(PROBE, "phpsave", str(users["administrator"]["id"]))
    require(
        saved
        == {
            "created": "Imported (saved 1, update false, due 20270301; after 1, update false, due 20270301, topics 0)",
            "updated": "Imported again (saved 2, update true, due 20270301; after 2, update true, due 20270301, topics 0)",
            "autoDraft": [
                "auto-draft",
                "Auto Draft (saved 3, update false, due unreadable; after 3, update false, due unreadable, topics -1)",
            ],
            # Four saves in this request: the task's create and update, the auto-draft and the post. The task type does
            # not support revisions, so its update saves no revision on the same action.
            "post": "Imported post (post update false, task after-saves 3, any saves 4)",
        },
        f"a save from PHP showed the save callbacks as {saved!r}",
    )
    direct = site.php(PROBE, "direct", str(created["id"]), BRIDGE)
    require(direct["writes"] == EXPECTED_WRITES, "unexpected direct writes:\n" + json.dumps(direct["writes"], indent=2))
    require(direct["can"] == EXPECTED_CAN, "unexpected meta capabilities:\n" + json.dumps(direct["can"], indent=2))
    # The auth callbacks themselves, asked as map_meta_cap asks them: their own
    # answer, whatever WordPress allowed so far.
    require(direct["filters"] == EXPECTED_FILTERS, "unexpected auth callback answers:\n" + json.dumps(direct["filters"], indent=2))

    writes = check_writes(site, users, plugin, scratch)
    reads = check_reads(site, users, reads_plugin, scratch)
    fields = check_fields(site, users, fields_plugin, scratch)
    hidden = check_hidden(site, users, hidden_plugin, scratch)
    failures = hostile_failures(site, users, scratch)
    require(failures == {}, "hostile post meta was not handled as expected:\n" + json.dumps(failures, indent=2))

    deactivated = site.php(PROBE, "deactivate", PLUGIN)
    require(
        deactivated
        == {
            "active": False,
            "postTypeExists": False,
            "taxonomiesExist": {TOPIC: False, LABEL: False},
            "rules": {"task": [], "topic": [], "label": []},
        },
        f"unexpected deactivation: {deactivated!r}",
    )
    status, _html = page(site.port(), "/task/write-the-report/")
    require(status == 404, f"the task's URL answered {status} after deactivation")
    status, _html = page(site.port(), "/topic/reports/")
    require(status == 404, f"the topic's URL answered {status} after deactivation")

    # The hostile text checks can fail: the same plugin without its protections, in a folder of its own.
    site.copy(weakened_copy(plugin, scratch), f"/var/www/html/wp-content/plugins/{SLUG}-weakened")
    activate(site, f"{SLUG}-weakened/{SLUG}.php")
    failures = hostile_failures(site, users, scratch)
    require(
        sorted(failures) == HOSTILE_CHECKS,
        f"the weakened copy passed {sorted(set(HOSTILE_CHECKS) - set(failures))}:\n" + json.dumps(failures, indent=2),
    )
    # The copy unserialized the text into an object, so the loader gave the empty default, which the page's helper writes
    # as "No date". With its protections the plugin showed the text itself for the same meta (failures == {} above). The
    # failure is only what the page shows, so the text is still stored: it was lost in reading, not in writing.
    for path in ("rest", "php"):
        shown = failures[f"{path}-due-serialized"]
        require(shown == f" shown {brief('<li title=\"No date\">No date</li>')}", f"the weakened copy did not unserialize the text: {shown}")
    return {
        "wordpress": registered["wordpressVersion"],
        "postType": POST_TYPE,
        "taxonomies": [TOPIC, LABEL],
        "rest": observed,
        "directWrites": len(EXPECTED_WRITES),
        "hostileMeta": HOSTILE_CHECKS,
        "writes": writes,
        "reads": reads,
        "fields": fields,
        "hidden": hidden,
        "rejectedTamperedPlans": len(PLAN_TAMPERING) + len(HIDDEN_TAMPERING),
        "deactivated": "types-taxonomies-and-urls-gone",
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
        reads_plugin = content_reads.build(runtime_root, projects)
        fields_plugin = content_reads.build(runtime_root, projects, content_fields.SLUG, content_fields.SOURCES)
        hidden_plugin = content_reads.build(runtime_root, projects, content_hidden.SLUG, content_hidden.SOURCES)
        with settings_lane.WordPressSite(f"wordpresshx-content-{Path(raw).name[-8:].lower()}") as site:
            result = exercise(site, plugin, reads_plugin, fields_plugin, hidden_plugin, Path(raw))
    print(json.dumps(result, sort_keys=True))


if __name__ == "__main__":
    main()
