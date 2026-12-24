#!/usr/bin/env python3
"""Typed reads of a Haxe-only plugin's posts, post meta and terms, built by wphx and run against real WordPress 7.0.

The plugin source is Haxe only: a post type from the class Task, whose three
fields are its post meta (a String, a Bool and an Int), a hierarchical
taxonomy Topic on tasks and core's posts, a flat taxonomy Label on tasks, and
REST routes whose handlers read with `Posts.find`, `Posts.list` and
`Terms.forPost`. The compiled wphx CLI given as the first argument builds it;
this script installs it on a fresh checksum-pinned WordPress 7.0/MySQL site,
seeds posts, terms and meta with WordPress's own functions (and, for values
that other code could have stored, rows written straight into the meta
table), and then calls the routes as a visitor and as users of each role.

Every case is checked twice:

- against a hand-written list of the posts' titles in order, with the total
  and the number of pages, derived from the seeded data and WordPress 7.0's
  rules below;
- against the same query written by hand as a PHP plugin would write it,
  with `new WP_Query` (scripts/scaffold/plugin-queries-wordpress.php), whose
  posts that the user may not read are left out as the core REST API leaves
  them out.

The rules the expectations come from: WP_Query orders by the `orderby` array
in turn, so the id breaks a tie of the date; MySQL compares titles in the
table's case-insensitive collation; `perm=editable` keeps another author's
draft or pending post only for a user who may edit others' posts, and
`perm=readable` another author's private post only for one who may read
private posts; WordPress's search leaves out password-protected posts for a
visitor; a term filter by slug includes the posts of child terms; a
`NOT EXISTS` clause matches a post without the key; `IN` keeps a value as it
is and `BINARY` compares bytes; a page past the last finds nothing and
WP_Query then counts nothing, which the reads count again without the page,
as the core REST API does. A post is read as `Posts.find` documents: the
stored value of each field, its first row when there are several, and the
default for no row or a value of another form; the link is get_permalink's,
and the date core REST's date_gmt (the site is in America/Chicago, six hours
behind UTC in January, and a draft without a GMT date gives its local date
read in that zone). Seven single reads are also compared with the same post
through core's own REST API (`/wp/v2/task_board_task/<id>`), a reader
independent of this one.

It also counts the database queries of a list route with one post and with
six, which must be equal: WP_Query fills the meta and term caches for every
post it finds, so each post's meta and terms cost no query of their own.
And it counts those of the same list with and without its total:
`Posts.list` must not run the query that counts the matching posts.

The parts of `with` (the author, the rendered excerpt and the featured image)
are compared with core's REST answer for the same post, and with the `<img>`
that WordPress's get_the_post_thumbnail gives, which the block
`task-board/cards` must print whole, with its srcset. Their queries are
counted for two posts and for six. The route `/tree` is the page tree of the
CLI's README.

The lists by IDs, without some posts, of several statuses and without pages
(`Posts.listAll`) are compared with hand-written titles. WP_Query has one
`perm` for all statuses, so for an author the drafts of others must be
missing beside the published posts of everybody, also in the total. Twelve
pages below one page show that a list is not cut at ten, also while another
plugin sets a page size, and that their number adds no query.

Last, it checks text that WordPress stores as HTML. Through core's REST API,
an editor creates the topic "Fish & Chips", and an author and the editor each
publish a task with an apostrophe and "&" in its title and that topic.
WordPress filters a term name with KSES on every save, and a title when the
user may not post unfiltered HTML (the author), so both store "&" as
"&amp;"; the editor's title is stored as typed. The plugin's block
`task-board/recent` lists the topic's tasks: its loader reads them with
`Posts.list` and `Terms.forPost`, and its server HXX prints each title and
topic name as text and in attributes. The rendered markup and the routes'
answers are compared with hand-written values, and the text a browser shows
from that markup with what the users typed: WordPress's esc_html and
esc_attr keep a stored character reference such as "&amp;", so nothing is
escaped twice.
"""

from __future__ import annotations

import base64
import html.parser
import json
import re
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
BOOTSTRAP = "Task\\Board\\Bootstrap"
PROBE = "/opt/wordpresshx/plugin-queries-wordpress.php"
NAMESPACE = "/task-board/v1"

SITE_SOURCE = """package task.board;

import task.board.editor.RecentEditor;
import task.board.markup.CardList;
import task.board.markup.RecentTasks;
import wordpresshx.WordPress;

/** A task board whose routes and block read its tasks, their meta and their topics. */
final class Site {
\tpublic static final definition = WordPress.plugin({
\t\tpostTypes: [PostTypes.of(Task, {plural: "Tasks", supports: [Title, Editor, Author, Excerpt, Thumbnail, PageAttributes]})],
\t\ttaxonomies: [
\t\t\tTaxonomies.of(Topic, {postTypes: [Task, Post], hierarchical: true}),
\t\t\tTaxonomies.of(Label, {postTypes: [Task]})
\t\t],
\t\troutes: [
\t\t\tRest.get("/tasks", Public, Board.list),
\t\t\tRest.get("/tasks/{id}", Public, Board.show),
\t\t\tRest.get("/titles", Public, Board.titles),
\t\t\tRest.get("/posts", Public, Board.posts),
\t\t\tRest.get("/posts/{id}/topics", Public, Board.postTopics),
\t\t\tRest.get("/pages", Public, Board.pages),
\t\t\tRest.get("/pages/{id}", Public, Board.page),
\t\t\tRest.get("/cards", Public, Cards.cards),
\t\t\tRest.get("/by", Public, Cards.by),
\t\t\tRest.get("/below", Public, Cards.below),
\t\t\tRest.get("/tree", Public, PageTree.rows),
\t\t\tRest.get("/chosen", Public, Lists.chosen),
\t\t\tRest.get("/chosen-pages", Public, Lists.chosenPages),
\t\t\tRest.get("/others", Public, Lists.others),
\t\t\tRest.get("/children", Public, Lists.children),
\t\t\tRest.get("/open", Public, Lists.open),
\t\t\tRest.get("/mixed", Public, Lists.mixed),
\t\t\tRest.get("/hidden", Public, Lists.hidden)
\t\t],
\t\tblocks: [
\t\t\tBlocks.dynamicBlock(Recent, {
\t\t\t\ttitle: "Recent tasks",
\t\t\t\tcategory: Widgets,
\t\t\t\tedit: RecentEditor.edit,
\t\t\t\tload: Board.recent,
\t\t\t\trender: RecentTasks.render
\t\t\t}),
\t\t\tBlocks.dynamicBlock(CardBlock, {
\t\t\t\tname: "task-board/cards",
\t\t\t\ttitle: "Task cards",
\t\t\t\tcategory: Widgets,
\t\t\t\tedit: RecentEditor.cards,
\t\t\t\tload: Cards.shown,
\t\t\t\trender: CardList.render
\t\t\t})
\t\t]
\t});
}
"""

RECENT_SOURCE = """package task.board;

/** The attributes of the block task-board/recent: the slug of the topic whose tasks it lists. */
@:structInit final class Recent {
\tpublic final topic = "";
}
"""

TASK_LINE_SOURCE = """package task.board;

/** One task of the block task-board/recent: its stored title and the stored names of its topics. */
typedef TaskLine = {
\tfinal title:String;
\tfinal topics:String;
}
"""

RECENT_EDITOR_SOURCE = """package task.board.editor;

/** The block task-board/recent in the block editor; the server lists the tasks (`RecentTasks.render`). */
final class RecentEditor {
\tpublic static function edit(props:EditProps<Recent>):BrowserNode {
\t\treturn <p {...BlockProps.edit({})}>Recent tasks: {props.attributes.topic}</p>;
\t}

\tpublic static function cards(props:EditProps<CardBlock>):BrowserNode {
\t\treturn <p {...BlockProps.edit({})}>Task cards: {props.attributes.count}</p>;
\t}
}
"""

# Server HXX: each String goes through esc_html as element text and esc_attr as an attribute value.
RECENT_TASKS_SOURCE = """package task.board.markup;

/** The front end of the block task-board/recent: each task's title and topics, as text and in attributes. */
final class RecentTasks {
\tpublic static function render(block:Recent, tasks:Array<TaskLine>):ServerMarkup {
\t\treturn <ul class="task-board-recent"><for {task in tasks}><li data-title={task.title} title={task.topics}>{task.title} <small>{task.topics}</small></li></for></ul>;
\t}
}
"""

CARD_BLOCK_SOURCE = """package task.board;

/** The attributes of the block task-board/cards: how many tasks it shows. */
@:structInit final class CardBlock {
\tpublic final count = 10;
}
"""

CARD_LINE_SOURCE = """package task.board;

import wordpresshx.api.RenderedContent;

/** One task of the block task-board/cards. */
typedef CardLine = {
\tfinal title:String;
\tfinal author:String;
\tfinal excerpt:RenderedContent;
\tfinal hasImage:Bool;
\tfinal image:RenderedContent;
}
"""

CARD_LIST_SOURCE = """package task.board.markup;

/** The front end of the block task-board/cards. */
final class CardList {
\tpublic static function render(block:CardBlock, cards:Array<CardLine>):ServerMarkup {
\t\treturn <div class="task-board-cards"><for {card in cards}><section><h3>{card.title}</h3><p>{card.author}</p><div>{card.excerpt}</div><if {card.hasImage}><div>{card.image}</div></if></section></for></div>;
\t}
}
"""

# A read with every part, for a route and for a block, and the lists by an author.
CARDS_SOURCE = """package task.board;

import wordpresshx.api.PostDate;
import wordpresshx.api.PostOf;
import wordpresshx.api.Posts;
import wordpresshx.api.WithAuthor;
import wordpresshx.api.WithFeaturedImage;
import wordpresshx.api.WithRenderedExcerpt;

typedef CardQuery = {
\t@:default(10) final per_page:Int;
\t@:default(1) final page:Int;
}

typedef CardView = {
\tfinal title:String;
\tfinal authorId:Int;
\tfinal author:String;
\tfinal excerpt:String;
\tfinal imageId:Int;
\tfinal image:String;
\tfinal alt:String;
\tfinal size:String;
\tfinal parentId:Int;
\tfinal menuOrder:Int;
\tfinal modified:PostDate;
}

typedef CardViews = {
\tfinal cards:Array<CardView>;
}

typedef IdQuery = {
\tfinal id:Int;
}

typedef Titles = {
\tfinal titles:Array<String>;
}

final class Cards {
\tpublic static function cards(query:CardQuery):CardViews {
\t\tfinal found = Posts.list(Task, {
\t\t\tperPage: query.per_page,
\t\t\tpage: query.page,
\t\t\twith: [Author, RenderedExcerpt, FeaturedImage(Medium)]
\t\t});
\t\treturn {cards: [for (task in found) view(task)]};
\t}

\tpublic static function by(query:IdQuery):Titles {
\t\treturn {titles: [for (task in Posts.list(Task, {author: query.id})) task.title]};
\t}

\tpublic static function below(query:IdQuery):Titles {
\t\treturn {titles: [for (page in Posts.list(Page, {parent: query.id})) page.title]};
\t}

\t/** The loader of the block task-board/cards. */
\tpublic static function shown(block:CardBlock):Array<CardLine> {
\t\treturn [
\t\t\tfor (task in Posts.list(Task, {perPage: block.count, with: [Author, RenderedExcerpt, FeaturedImage(Medium)]}))
\t\t\t\t{
\t\t\t\t\ttitle: task.title,
\t\t\t\t\tauthor: byline(task),
\t\t\t\t\texcerpt: task.renderedExcerpt ?? Posts.noContent(),
\t\t\t\t\thasImage: task.featuredImage != null,
\t\t\t\t\timage: task.featuredImage?.html ?? Posts.noContent()
\t\t\t\t}
\t\t];
\t}

\tstatic function byline(task:PostOf<Task> & WithAuthor):String {
\t\treturn task.author == null ? "nobody" : task.author.name;
\t}

\tstatic function view(task:PostOf<Task> & WithAuthor & WithRenderedExcerpt & WithFeaturedImage):CardView {
\t\tfinal image = task.featuredImage;
\t\treturn {
\t\t\ttitle: task.title,
\t\t\tauthorId: task.authorId,
\t\t\tauthor: byline(task),
\t\t\texcerpt: task.renderedExcerpt == null ? "none" : Std.string(task.renderedExcerpt),
\t\t\timageId: image == null ? 0 : image.id,
\t\t\timage: image == null ? "none" : image.url,
\t\t\talt: image == null ? "" : image.alt,
\t\t\tsize: image == null ? "" : image.width + "x" + image.height,
\t\t\tparentId: task.parentId,
\t\t\tmenuOrder: task.menuOrder,
\t\t\tmodified: task.modified
\t\t};
\t}
}
"""

# The lists by IDs, without some posts, of several statuses and without pages. `/hidden` shows what no plugin may show a visitor.
LISTS_SOURCE = """package task.board;

import task.board.Cards.IdQuery;
import task.board.Cards.Titles;
import wordpresshx.api.PostList;
import wordpresshx.api.PostOf;
import wordpresshx.api.PostStatus;
import wordpresshx.api.Posts;

typedef ChosenQuery = {
\t/** IDs with commas between them, as a meta field can hold them. */
\tfinal ids:String;
\t@:default("") final exclude:String;
}

typedef PageQuery = {
\t@:default(10) final per_page:Int;
\t@:default(1) final page:Int;
}

typedef TitlePage = {
\tfinal titles:Array<String>;
\tfinal total:Int;
\tfinal pages:Int;
}

final class Lists {
\tstatic final OPEN:Array<PostStatus> = [Draft, Pending];

\tpublic static function chosen(query:ChosenQuery):TitlePage {
\t\treturn page(Posts.listWithTotal(Task, {ids: ids(query.ids), exclude: ids(query.exclude)}));
\t}

\tpublic static function chosenPages(query:ChosenQuery):Titles {
\t\treturn {titles: [for (page in Posts.list(Page, {ids: ids(query.ids)})) page.title]};
\t}

\tpublic static function others(query:ChosenQuery):Titles {
\t\treturn {titles: [for (task in Posts.list(Task, {exclude: ids(query.ids)})) task.title]};
\t}

\tpublic static function children(query:IdQuery):Titles {
\t\treturn {titles: [for (page in Posts.listAll(Page, {parent: query.id, orderBy: MenuOrder, order: Asc})) page.title]};
\t}

\tpublic static function open(query:PageQuery):TitlePage {
\t\treturn page(Posts.listWithTotal(Task, {status: OPEN, perPage: query.per_page, page: query.page}));
\t}

\tpublic static function mixed(query:PageQuery):TitlePage {
\t\treturn page(Posts.listWithTotal(Task, {status: [Publish, Draft, Private], perPage: query.per_page, page: query.page}));
\t}

\tpublic static function hidden():Titles {
\t\treturn {titles: [for (task in Posts.listAllWithoutPermissionCheck(Task, {status: [Draft, Private]})) task.title]};
\t}

\tstatic function ids(text:String):Array<Int> {
\t\treturn [for (id in text.split(",")) Std.parseInt(id) ?? 0];
\t}

\tstatic function page(found:PostList<PostOf<Task>>):TitlePage {
\t\treturn {titles: [for (task in found.posts) task.title], total: found.total, pages: found.pages};
\t}
}
"""

# The page tree of packages/cli/README.md.
PAGE_TREE_SOURCE = """package task.board;

import wordpresshx.api.Post;
import wordpresshx.api.Posts;

typedef PageRow = {
\tfinal title:String;
\tfinal link:String;
\tfinal level:Int;
}

final class PageTree {
\t/** Every published page below its parent. A page whose parent is not published is at the top. */
\tpublic static function rows():Array<PageRow> {
\t\tfinal pages = Posts.listAll(Page, {orderBy: MenuOrder, order: Asc});
\t\tfinal listed = [for (page in pages) page.id => true];
\t\tfinal children:Map<Int, Array<Post>> = [];
\t\tfor (page in pages) {
\t\t\tfinal parent = listed.exists(page.parentId) ? page.parentId : 0;
\t\t\tfinal siblings = children[parent] ?? [];
\t\t\tsiblings.push(page);
\t\t\tchildren[parent] = siblings;
\t\t}
\t\tfinal rows:Array<PageRow> = [];
\t\tfunction add(parent:Int, level:Int):Void {
\t\t\tfor (page in children[parent] ?? []) {
\t\t\t\trows.push({title: page.title, link: page.link, level: level});
\t\t\t\tadd(page.id, level + 1);
\t\t\t}
\t\t}
\t\tadd(0, 0);
\t\treturn rows;
\t}
}
"""

TASK_SOURCE = """package task.board;

/** A task, the post type `task_board_task`; each field is one of its post meta values. */
@:structInit final class Task {
\tpublic final due = "";
\tpublic final done = false;
\tpublic final estimate = 1;
\t@:key("task_pinned") public final pinned = true;
}
"""

TOPIC_SOURCE = """package task.board;

/** A topic of tasks and posts. */
@:structInit final class Topic {}
"""

LABEL_SOURCE = """package task.board;

/** A label of tasks. */
@:structInit final class Label {}
"""

# The routes' handlers. `meta` names one field in the source, so a handler that filters by one of
# several fields has one call for each.
BOARD_SOURCE = """package task.board;

import wordpresshx.api.Post;
import wordpresshx.api.PostDate;
import wordpresshx.api.PostList;
import wordpresshx.api.PostOf;
import wordpresshx.api.PostOrderBy;
import wordpresshx.api.PostStatus;
import wordpresshx.api.Posts;
import wordpresshx.api.SortOrder;
import wordpresshx.api.Term;
import wordpresshx.api.Terms;

typedef TaskQuery = {
\t@:default(Publish) final status:PostStatus;
\t@:default(10) final per_page:Int;
\t@:default(1) final page:Int;
\t@:default(Date) final order_by:PostOrderBy;
\t@:default(Desc) final order:SortOrder;
\tfinal ?search:String;
\tfinal ?topic:String;
\tfinal ?due:String;
\tfinal ?done:Bool;
\tfinal ?estimate:Int;
\tfinal ?pinned:Bool;
}

typedef TitleQuery = {
\tfinal total:Bool;
\tfinal page:Int;
}

typedef TitleList = {
\tfinal titles:Array<String>;
}

typedef PostQuery = {
\tfinal type:String;
\tfinal ?topic:String;
}

typedef TaskView = {
\tfinal id:Int;
\tfinal status:PostStatus;
\tfinal title:String;
\tfinal slug:String;
\tfinal link:String;
\tfinal date:PostDate;
\tfinal due:String;
\tfinal done:Bool;
\tfinal estimate:Int;
\tfinal pinned:Bool;
\tfinal topics:Array<Term>;
\tfinal labels:Array<Term>;
}

typedef TaskPage = {
\tfinal tasks:Array<TaskView>;
\tfinal total:Int;
\tfinal pages:Int;
}

typedef PostPage = {
\tfinal posts:Array<Post>;
\tfinal total:Int;
\tfinal pages:Int;
}

typedef TopicList = {
\tfinal topics:Array<Term>;
}

final class Board {
\tpublic static function list(query:TaskQuery):TaskPage {
\t\tfinal found = if (query.due != null) {
\t\t\tPosts.listWithTotal(Task, {
\t\t\t\tstatus: query.status,
\t\t\t\tperPage: query.per_page,
\t\t\t\tpage: query.page,
\t\t\t\torderBy: query.order_by,
\t\t\t\torder: query.order,
\t\t\t\tsearch: query.search,
\t\t\t\tterm: {taxonomy: Topic, slug: query.topic},
\t\t\t\tmeta: {due: query.due}
\t\t\t});
\t\t} else if (query.done != null) {
\t\t\tPosts.listWithTotal(Task, {
\t\t\t\tstatus: query.status,
\t\t\t\tperPage: query.per_page,
\t\t\t\tpage: query.page,
\t\t\t\torderBy: query.order_by,
\t\t\t\torder: query.order,
\t\t\t\tsearch: query.search,
\t\t\t\tterm: {taxonomy: Topic, slug: query.topic},
\t\t\t\tmeta: {done: query.done}
\t\t\t});
\t\t} else if (query.pinned != null) {
\t\t\tPosts.listWithTotal(Task, {
\t\t\t\tstatus: query.status,
\t\t\t\tperPage: query.per_page,
\t\t\t\tpage: query.page,
\t\t\t\torderBy: query.order_by,
\t\t\t\torder: query.order,
\t\t\t\tsearch: query.search,
\t\t\t\tterm: {taxonomy: Topic, slug: query.topic},
\t\t\t\tmeta: {pinned: query.pinned}
\t\t\t});
\t\t} else if (query.estimate != null) {
\t\t\tPosts.listWithTotal(Task, {
\t\t\t\tstatus: query.status,
\t\t\t\tperPage: query.per_page,
\t\t\t\tpage: query.page,
\t\t\t\torderBy: query.order_by,
\t\t\t\torder: query.order,
\t\t\t\tsearch: query.search,
\t\t\t\tterm: {taxonomy: Topic, slug: query.topic},
\t\t\t\tmeta: {estimate: query.estimate}
\t\t\t});
\t\t} else {
\t\t\tPosts.listWithTotal(Task, {
\t\t\t\tstatus: query.status,
\t\t\t\tperPage: query.per_page,
\t\t\t\tpage: query.page,
\t\t\t\torderBy: query.order_by,
\t\t\t\torder: query.order,
\t\t\t\tsearch: query.search,
\t\t\t\tterm: {taxonomy: Topic, slug: query.topic}
\t\t\t});
\t\t};
\t\treturn {tasks: [for (task in found.posts) view(task)], total: found.total, pages: found.pages};
\t}

\t/** Two titles, by the list without a total or by the one with it. */
\tpublic static function titles(query:TitleQuery):TitleList {
\t\tfinal tasks = query.total ? Posts.listWithTotal(Task, {page: query.page, perPage: 2}).posts : Posts.list(Task, {page: query.page, perPage: 2});
\t\treturn {titles: [for (task in tasks) task.title]};
\t}

\tpublic static function show(id:Int):Null<TaskView> {
\t\tfinal task = Posts.find(Task, id);
\t\treturn task == null ? null : view(task);
\t}

\tpublic static function posts(query:PostQuery):PostPage {
\t\tfinal found:PostList<Post> = query.type == "page" ? Posts.listWithTotal(Page) : Posts.listWithTotal(Post, {term: {taxonomy: Topic, slug: query.topic}});
\t\treturn {posts: found.posts, total: found.total, pages: found.pages};
\t}

\tpublic static function postTopics(id:Int):Null<TopicList> {
\t\tfinal topics = Terms.forPost(Topic, Posts.find(Post, id));
\t\treturn topics == null ? null : {topics: topics};
\t}

\tpublic static function pages():PostPage {
\t\tfinal found = Posts.listWithTotal(Page);
\t\treturn {posts: found.posts, total: found.total, pages: found.pages};
\t}

\tpublic static function page(id:Int):Null<Post> {
\t\treturn Posts.find(Page, id);
\t}

\t/** The loader of the block task-board/recent: the published tasks of its topic, by title. */
\tpublic static function recent(block:Recent):Array<TaskLine> {
\t\tfinal found = Posts.list(Task, {orderBy: Title, order: Asc, term: {taxonomy: Topic, slug: block.topic}});
\t\treturn [for (task in found) {title: task.title, topics: names(Terms.forPost(Topic, task))}];
\t}

\tstatic function names(terms:Null<Array<Term>>):String {
\t\treturn terms == null ? "" : [for (term in terms) term.name].join(", ");
\t}

\tstatic function view(task:PostOf<Task>):TaskView {
\t\tfinal topics = Terms.forPost(Topic, task);
\t\tfinal labels = Terms.forPost(Label, task);
\t\treturn {
\t\t\tid: task.id,
\t\t\tstatus: task.status,
\t\t\ttitle: task.title,
\t\t\tslug: task.slug,
\t\t\tlink: task.link,
\t\t\tdate: task.date,
\t\t\tdue: task.meta.due,
\t\t\tdone: task.meta.done,
\t\t\testimate: task.meta.estimate,
\t\t\tpinned: task.meta.pinned,
\t\t\ttopics: topics == null ? [] : topics,
\t\t\tlabels: labels == null ? [] : labels
\t\t};
\t}
}
"""

# Test harness only: the lane serves WordPress over plain HTTP on 127.0.0.1, where WordPress
# disables application passwords unless a site opts in. The second filter counts the database
# queries of each of the plugin's routes, from before the route is matched to its answer.
MU_PLUGIN = """<?php
add_filter( 'wp_is_application_passwords_available', '__return_true' );
add_filter( 'rest_pre_dispatch', static function ( $result ) {
\tglobal $wpdb;
\t$GLOBALS['wordpresshx_queries_before'] = $wpdb->num_queries;
\treturn $result;
} );
add_filter( 'rest_post_dispatch', static function ( $response, $server, $request ) {
\tglobal $wpdb;
\tif ( $response instanceof WP_REST_Response && 0 === strpos( $request->get_route(), '/task-board/v1/' ) ) {
\t\t$response->header( 'X-WordPressHx-Queries', (string) ( $wpdb->num_queries - $GLOBALS['wordpresshx_queries_before'] ) );
\t}
\treturn $response;
}, 10, 3 );
// Another plugin, for a request that asks for it, that shows few posts on each page, asks for every status, or suppresses the SQL filters.
foreach ( array(
\t'small_pages' => array( 'posts_per_page', 3 ),
\t'every_status' => array( 'post_status', array( 'publish', 'future', 'draft', 'pending', 'private' ) ),
\t'no_filters' => array( 'suppress_filters', true ),
) as $asked => $change ) {
\tif ( isset( $_GET[ $asked ] ) ) {
\t\tadd_action( 'pre_get_posts', static function ( $query ) use ( $change ) {
\t\t\t$query->set( $change[0], $change[1] );
\t\t} );
\t}
}
"""

PUBLISHED = ["Lambda secret", "Epsilon", "Delta", "Gamma", "beta", "Alpha"]

# (case, user, query string of /tasks, titles in order, total, pages). Each case is also the name of
# the hand-written WP_Query of the probe; "visitor" is no user.
LIST_CASES: list[tuple[str, str, dict[str, str], list[str], int, int]] = [
    # Newest first; Delta and Gamma share a date, and the higher id comes first. The
    # password-protected post is listed, as core REST lists it.
    ("default", "visitor", {}, PUBLISHED, 6, 1),
    # An empty slug, as `?topic=` sends it, is no topic filter, as no slug is.
    ("default", "visitor", {"topic": ""}, PUBLISHED, 6, 1),
    # The table's collation ignores letter case: beta comes between Alpha and Delta.
    ("title", "visitor", {"order_by": "title", "order": "ASC"}, ["Alpha", "beta", "Delta", "Epsilon", "Gamma", "Lambda secret"], 6, 1),
    # Menu orders 0, 0, 1, 2, 2, 3; the lower id first within each.
    ("menu order", "visitor", {"order_by": "menu_order", "order": "ASC"}, ["Epsilon", "Lambda secret", "beta", "Gamma", "Delta", "Alpha"], 6, 1),
    # Alpha, the oldest, was saved again after all the others.
    ("modified", "visitor", {"order_by": "modified"}, ["Alpha", "Lambda secret", "Epsilon", "Delta", "Gamma", "beta"], 6, 1),
    ("page 2", "visitor", {"per_page": "2", "page": "2"}, ["Delta", "Gamma"], 6, 3),
    # Past the last page: no posts, and the total of all of them.
    ("page 4", "visitor", {"per_page": "2", "page": "4"}, [], 6, 3),
    # WordPress leaves the password-protected post out of a visitor's search only.
    ("search", "visitor", {"search": "secret"}, [], 0, 0),
    ("search", "wordpresshx_admin", {"search": "secret"}, ["Lambda secret"], 1, 1),
    # The parent topic includes the post of its child topic Sink; the draft with the topic is not published.
    ("kitchen", "visitor", {"topic": "kitchen-bath"}, ["beta", "Alpha"], 2, 1),
    ("sink", "visitor", {"topic": "sink"}, ["beta"], 1, 1),
    # Exactly "Monday": not "monday", not "Monday " with its space; Epsilon has a second due row
    # "Monday", which matches although the post reads its first row, "Tuesday".
    ("due Monday", "visitor", {"due": "Monday"}, ["Epsilon", "Alpha"], 2, 1),
    # The default "": the tasks without a due row.
    ("due empty", "visitor", {"due": ""}, ["Lambda secret", "Gamma"], 2, 1),
    # The default false: '0' (beta), '' (Delta, written by other code) and no row (Lambda, Gamma);
    # not Epsilon's "yes", which reads as false but is not a stored false.
    ("done false", "visitor", {"done": "false"}, ["Lambda secret", "Delta", "Gamma", "beta"], 4, 1),
    ("done true", "visitor", {"done": "true"}, ["Alpha"], 1, 1),
    # The default 1: Delta's stored '1' and no row; not Epsilon's '042'.
    ("estimate 1", "visitor", {"estimate": "1"}, ["Lambda secret", "Delta", "Gamma"], 3, 1),
    ("estimate 5", "visitor", {"estimate": "5"}, ["Alpha"], 1, 1),
    # A Bool whose default is true: only Alpha stores false.
    ("pinned true", "visitor", {"pinned": "true"}, ["Lambda secret", "Epsilon", "Delta", "Gamma", "beta"], 5, 1),
    ("pinned false", "visitor", {"pinned": "false"}, ["Alpha"], 1, 1),
    # Drafts: an author's own, an editor's every one (the one without an author too), a visitor's none.
    ("draft", "wordpresshx_author", {"status": "draft"}, ["Zeta draft"], 1, 1),
    ("draft", "wordpresshx_editor", {"status": "draft"}, ["Nu orphan", "Mu draft", "Zeta draft"], 3, 1),
    ("draft", "visitor", {"status": "draft"}, [], 0, 0),
    # Private: its author's and an administrator's; not another author's.
    ("private", "wordpresshx_other", {"status": "private"}, ["Eta private"], 1, 1),
    ("private", "wordpresshx_admin", {"status": "private"}, ["Eta private"], 1, 1),
    ("private", "wordpresshx_author", {"status": "private"}, [], 0, 0),
    ("pending", "wordpresshx_author", {"status": "pending"}, ["Theta pending"], 1, 1),
    ("future", "wordpresshx_admin", {"status": "future"}, ["Iota future"], 1, 1),
    ("future", "visitor", {"status": "future"}, [], 0, 0),
    ("kitchen done title", "visitor", {"topic": "kitchen-bath", "done": "true", "order_by": "title", "order": "ASC"}, ["Alpha"], 1, 1),
]

# Where the hand-written WP_Query gives another answer than the typed read, and why: for user 0,
# perm=editable keeps the posts whose author is 0, so WP_Query counts the draft without an author for
# a visitor, who may read none of it (core REST refuses a draft list to a visitor).
NATIVE_DIFFERS: dict[tuple[str, str], dict[str, object]] = {("draft", "visitor"): {"titles": [], "total": 1, "pages": 1}}

# (case, query string of /posts, titles, total, pages): core's posts and pages as `Post` records.
POST_CASES: list[tuple[str, dict[str, str], list[str], int, int]] = [
    ("posts kitchen", {"type": "post", "topic": "kitchen-bath"}, ["News post"], 1, 1),
    ("posts", {"type": "post"}, ["Other post", "News post"], 2, 1),
    ("pages", {"type": "page"}, ["Orphan page", "Team page", "History page", "About page"], 4, 1),
]


def run(arguments: list[str], **options) -> subprocess.CompletedProcess[str]:
    return subprocess.run(arguments, text=True, capture_output=True, check=True, **options)


def require(condition: bool, message: str) -> None:
    if not condition:
        raise SystemExit(message)


def probe(site, *arguments: str) -> object:
    """One mode of the PHP probe in the site's container, as JSON; its own output when it fails."""
    result = subprocess.run(
        [*site.compose, "exec", "--no-TTY", "wordpress-mysql", "php", "-d", "display_errors=1", PROBE, *arguments],
        text=True,
        capture_output=True,
        check=False,
    )
    require(result.returncode == 0, f"the probe's {' '.join(arguments)} failed ({result.returncode}):\n{result.stdout}\n{result.stderr}")
    return json.loads(result.stdout)


def build_plugin(runtime_root: Path, parent: Path) -> Path:
    cli = ["node", str(runtime_root.resolve() / "index.js")]
    run([*cli, "new", "plugin", SLUG, "--project", str(parent), "--json"])
    project = parent / SLUG
    source_root = project / "src/task/board"
    for name, source in (
        ("Site", SITE_SOURCE),
        ("Task", TASK_SOURCE),
        ("Topic", TOPIC_SOURCE),
        ("Label", LABEL_SOURCE),
        ("Board", BOARD_SOURCE),
        ("Recent", RECENT_SOURCE),
        ("TaskLine", TASK_LINE_SOURCE),
        ("editor/RecentEditor", RECENT_EDITOR_SOURCE),
        ("markup/RecentTasks", RECENT_TASKS_SOURCE),
        ("CardBlock", CARD_BLOCK_SOURCE),
        ("CardLine", CARD_LINE_SOURCE),
        ("Cards", CARDS_SOURCE),
        ("Lists", LISTS_SOURCE),
        ("PageTree", PAGE_TREE_SOURCE),
        ("markup/CardList", CARD_LIST_SOURCE),
    ):
        (source_root / f"{name}.hx").write_text(source, encoding="utf-8")
    result = subprocess.run([*cli, "build", "--project", str(project), "--json"], text=True, capture_output=True, check=False)
    require(result.returncode == 0, f"wphx build failed ({result.returncode}):\n{result.stdout}\n{result.stderr}")
    events = [json.loads(line) for line in result.stdout.splitlines()]
    quality = next(event for event in events if event.get("stage") == "format-and-static-check" and event.get("event") == "stage-completed")
    require(quality["status"] == "passed", f"generated PHP quality gate did not pass: {quality!r}")
    return project / "build/wordpress" / SLUG


class Rest:
    def __init__(self, base_url: str, users: dict[str, dict[str, object]]) -> None:
        self.base_url = base_url
        self.users = {str(user["login"]): user for user in users.values()}

    def get(self, path: str, login: str, query: dict[str, str] | None = None) -> tuple[int, object, dict[str, str]]:
        return self.core(NAMESPACE + path, login, query)

    def core(
        self, route: str, login: str, query: dict[str, str] | None = None, body: dict[str, object] | None = None
    ) -> tuple[int, object, dict[str, str]]:
        """GET `route`, or POST `body` to it as JSON, as `login`."""
        parameters = {"rest_route": route, **(query or {})}
        url = self.base_url + "/?" + urllib.parse.urlencode(parameters)
        headers = {"Accept": "application/json"}
        if login != "visitor":
            user = self.users[login]
            headers["Authorization"] = "Basic " + base64.b64encode(f"{user['login']}:{user['password']}".encode()).decode()
        data = None
        if body is not None:
            headers["Content-Type"] = "application/json"
            data = json.dumps(body).encode()
        request = urllib.request.Request(url, data=data, headers=headers, method="GET" if body is None else "POST")
        try:
            with urllib.request.urlopen(request, timeout=30) as response:
                return response.status, json.loads(response.read()), dict(response.headers)
        except urllib.error.HTTPError as error:
            return error.code, json.loads(error.read()), dict(error.headers)


def task_view(
    seed: dict[str, object], title: str, status: str, link: str, date: str, meta: tuple[str, bool, int, bool], topics: list[object], labels: list[object]
) -> object:
    ids = seed["ids"]
    return {
        "id": ids[title],
        "status": status,
        "title": title,
        # wp_insert_post gives a draft no slug until it is published.
        "slug": "" if status == "draft" else title.lower().replace(" ", "-"),
        "link": link,
        "date": date,
        "due": meta[0],
        "done": meta[1],
        "estimate": meta[2],
        "pinned": meta[3],
        "topics": topics,
        "labels": labels,
    }


def check_lists(site, rest: Rest) -> int:
    checked = 0
    for case, login, query, titles, total, pages in LIST_CASES:
        status, answer, _headers = rest.get("/tasks", login, query)
        require(status == 200, f"{case} as {login}: {status} {answer!r}")
        typed = {"titles": [task["title"] for task in answer["tasks"]], "total": answer["total"], "pages": answer["pages"]}
        expected = {"titles": titles, "total": total, "pages": pages}
        require(typed == expected, f"{case} as {login}: the typed read gave {typed!r}, expected {expected!r}")
        oracle = probe(site, "oracle", case, login)
        native = {"titles": oracle["titles"], "total": oracle["total"], "pages": oracle["pages"]}
        expected_native = NATIVE_DIFFERS.get((case, login), expected)
        require(native == expected_native, f"{case} as {login}: the hand-written WP_Query gave {native!r}, expected {expected_native!r}")
        checked += 1
    for case, query, titles, total, pages in POST_CASES:
        status, answer, _headers = rest.get("/posts", "visitor", query)
        require(status == 200, f"{case}: {status} {answer!r}")
        typed = {"titles": [post["title"] for post in answer["posts"]], "total": answer["total"], "pages": answer["pages"]}
        require(
            typed == {"titles": titles, "total": total, "pages": pages} and all(post["type"] == query["type"] for post in answer["posts"]),
            f"{case}: the typed read gave {answer!r}",
        )
        oracle = probe(site, "oracle", case, "visitor")
        require(
            {"titles": oracle["titles"], "total": oracle["total"], "pages": oracle["pages"]} == {"titles": titles, "total": total, "pages": pages},
            f"{case}: the hand-written WP_Query gave {oracle!r}",
        )
        checked += 1
    # WP_Query itself reports no pages for an empty page past the last; the reads count again.
    past = probe(site, "oracle", "page 4", "visitor")
    require(past["wpMaxNumPages"] == 0, f"WP_Query's max_num_pages of a page past the last is not 0: {past!r}")
    return checked


def check_reads(site, rest: Rest, seed: dict[str, object]) -> int:
    ids, terms, home = seed["ids"], seed["terms"], seed["home"]
    kitchen = {"id": terms["kitchen"], "name": "Kitchen &amp; bath", "slug": "kitchen-bath", "parentId": 0}
    sink = {"id": terms["sink"], "name": "Sink", "slug": "sink", "parentId": terms["kitchen"]}
    garden = {"id": terms["garden"], "name": "Garden", "slug": "garden", "parentId": 0}
    urgent = {"id": terms["urgent"], "name": "Urgent", "slug": "urgent", "parentId": 0}
    link = lambda slug: f"{home}/task/{slug}/"  # noqa: E731
    draft_link = lambda title: f"{home}/?post_type=task_board_task&p={ids[title]}"  # noqa: E731
    # The site is in America/Chicago, six hours behind UTC in January: 10:00 there is 16:00 UTC.
    cases = [
        # (title, user, status, answer)
        ("Alpha", "visitor", 200, task_view(seed, "Alpha", "publish", link("alpha"), "2026-01-01T16:00:00Z", ("Monday", True, 5, False), [kitchen], [urgent])),
        ("beta", "visitor", 200, task_view(seed, "beta", "publish", link("beta"), "2026-01-02T16:00:00Z", ("monday", False, 2, True), [sink], [])),
        # No meta row: the defaults.
        ("Gamma", "visitor", 200, task_view(seed, "Gamma", "publish", link("gamma"), "2026-01-03T16:00:00Z", ("", False, 1, True), [garden], [])),
        ("Delta", "visitor", 200, task_view(seed, "Delta", "publish", link("delta"), "2026-01-03T16:00:00Z", ("Monday ", False, 1, True), [], [])),
        # The first of two due rows; "yes" and "042" read as the defaults.
        ("Epsilon", "visitor", 200, task_view(seed, "Epsilon", "publish", link("epsilon"), "2026-01-04T16:00:00Z", ("Tuesday", False, 1, True), [], [])),
        # Its title and meta, as core REST gives them, without a password.
        ("Lambda secret", "visitor", 200, task_view(seed, "Lambda secret", "publish", link("lambda-secret"), "2026-01-09T16:00:00Z", ("", False, 1, True), [], [])),
        # A draft: not for a visitor or another author; for its author and an editor, with the link of a
        # draft and, since its GMT date is zero, its local date read in the site's time zone.
        ("Zeta draft", "visitor", 404, None),
        ("Zeta draft", "wordpresshx_other", 404, None),
        ("Zeta draft", "wordpresshx_author", 200, task_view(seed, "Zeta draft", "draft", draft_link("Zeta draft"), "", ("Draft", True, 8, True), [kitchen], [])),
        ("Zeta draft", "wordpresshx_editor", 200, task_view(seed, "Zeta draft", "draft", draft_link("Zeta draft"), "", ("Draft", True, 8, True), [kitchen], [])),
        ("Eta private", "wordpresshx_author", 404, None),
        ("Eta private", "wordpresshx_admin", 200, None),
        ("Kappa trash", "wordpresshx_admin", 404, None),
        # A post of core's post type is not a task.
        ("News post", "wordpresshx_admin", 404, None),
    ]
    answers = {}
    for title, login, expected_status, expected in cases:
        status, answer, _headers = rest.get(f"/tasks/{ids[title]}", login)
        require(status == expected_status, f"/tasks/{title} as {login}: {status} {answer!r}")
        if expected is not None:
            require(answer == expected, f"/tasks/{title} as {login}:\n  actual:   {answer!r}\n  expected: {expected!r}")
        answers[(title, login)] = answer
    # The same posts through core's own REST API, an independent reader: the id, status, slug, link,
    # date_gmt and meta agree. Not Epsilon, whose "yes" and "042" core REST answers otherwise (below)
    # where the typed read gives the defaults.
    for title, login in (
        ("Alpha", "visitor"),
        ("beta", "visitor"),
        ("Gamma", "visitor"),
        ("Delta", "visitor"),
        ("Lambda secret", "visitor"),
        ("Zeta draft", "wordpresshx_author"),
        ("Eta private", "wordpresshx_admin"),
    ):
        status, core, _headers = rest.core(f"/wp/v2/task_board_task/{ids[title]}", login)
        require(status == 200, f"core REST of {title} as {login}: {status} {core!r}")
        typed = answers[(title, login)]
        seen = {
            "id": core["id"],
            "status": core["status"],
            "slug": core["slug"],
            "link": core["link"],
            # A draft that nobody gave a date has none; core REST answers that of its last save.
            "date": "" if core["status"] == "draft" else core["date_gmt"] + "Z",
            "due": core["meta"]["_task_board_due"],
            "done": core["meta"]["_task_board_done"],
            "estimate": core["meta"]["_task_board_estimate"],
            "pinned": core["meta"]["task_pinned"],
        }
        require(seen == {key: typed[key] for key in seen}, f"{title} as {login}: core REST gives {seen!r}, the typed read {typed!r}")
    # Core REST validates a value against the field's schema, then converts it
    # (WP_REST_Meta_Fields::prepare_value): '042' is the integer 42, 'yes' is no boolean (rest_is_boolean)
    # and gives null. Both read as the defaults, false and 1, with the typed read.
    status, core, _headers = rest.core(f"/wp/v2/task_board_task/{ids['Epsilon']}", "visitor")
    require(
        status == 200 and {key: core["meta"][key] for key in ("_task_board_due", "_task_board_done", "_task_board_estimate")}
        == {"_task_board_due": "Tuesday", "_task_board_done": None, "_task_board_estimate": 42},
        f"core REST of Epsilon: {status} {core!r}",
    )
    for title, expected in (("News post", [kitchen]), ("Other post", [])):
        status, answer, _headers = rest.get(f"/posts/{ids[title]}/topics", "visitor")
        require(status == 200 and answer == {"topics": expected}, f"topics of {title}: {status} {answer!r}")
    # A page is not a post of core's post type `post`, and a task is neither.
    for title in ("About page", "Alpha"):
        status, answer, _headers = rest.get(f"/posts/{ids[title]}/topics", "visitor")
        require(status == 404, f"topics of {title}: {status} {answer!r}")
    # Posts.find(Page, id): the page as a Post record, and no page for a blog post's id.
    status, answer, _headers = rest.get(f"/pages/{ids['About page']}", "visitor")
    require(
        status == 200
        and answer
        == {
            "id": ids["About page"],
            "type": "page",
            "status": "publish",
            "title": "About page",
            "slug": "about-page",
            "link": f"{seed['home']}/about-page/",
            "date": "2026-01-12T16:00:00Z",
            "authorId": rest.users["wordpresshx_admin"]["id"],
            "parentId": 0,
            "menuOrder": 0,
            "modified": "2026-01-12T16:00:00Z",
        },
        f"/pages/About page: {status} {answer!r}",
    )
    status, answer, _headers = rest.get(f"/pages/{ids['News post']}", "visitor")
    require(status == 404, f"/pages/News post: {status} {answer!r}")
    return len(cases) + 8 + 6


def check_query_counts(rest: Rest) -> dict[str, int]:
    """The list's queries do not grow with its posts: their meta and terms come from the caches WP_Query fills.

    Both lists hold a post with a topic (beta alone is page 5 of one post per page), since filling the
    term cache loads the terms' objects only when the posts have terms.
    """
    counts = {}
    for name, query in (("one", {"per_page": "1", "page": "5"}), ("six", {})):
        status, answer, headers = rest.get("/tasks", "visitor", query)
        titles = [task["title"] for task in answer["tasks"]] if status == 200 else []
        require(titles == (["beta"] if name == "one" else PUBLISHED), f"the {name} list answered {status} {answer!r}")
        counts[name] = int(headers["X-WordPressHx-Queries"])
    require(counts["one"] == counts["six"], f"the list of six posts ran more queries than the list of one: {counts!r}")
    # Only a list that asks for the total pays for it: SELECT FOUND_ROWS() for a page with posts, and for a page
    # past the end, where WordPress counts nothing, a second WP_Query with its FOUND_ROWS().
    for name, page, posts, extra in (("page 1", 1, PUBLISHED[:2], 1), ("past the end", 9, [], 2)):
        ran = {}
        for total in ("false", "true"):
            status, answer, headers = rest.get("/titles", "visitor", {"total": total, "page": str(page)})
            require(status == 200 and answer == {"titles": posts}, f"the titles, {name}, total {total}: {status} {answer!r}")
            ran[total] = int(headers["X-WordPressHx-Queries"])
        require(ran["true"] - ran["false"] == extra, f"the total of {name} costs {extra} more queries than the list alone: {ran!r}")
        counts[name], counts[f"{name}, with the total"] = ran["false"], ran["true"]
    return counts


# What seed gives the published tasks, newest first: (title, author, excerpt, image). A password that nobody gave hides the
# excerpt; "nobody" is no author, or a user who is gone; WordPress takes an excerpt from the content of a task without one.
# The image of beta is a PDF.
CARDS = [
    ("Lambda secret", "wordpresshx_admin", "none", ""),
    ("Epsilon", "nobody", "<p>The text of Epsilon.</p>\n", ""),
    ("Delta", "nobody", "<p>The text of Delta.</p>\n", ""),
    ("Gamma", "The other", "<p>The text of Gamma.</p>\n", "jam"),
    ("beta", "The author", "<p>The text of beta.</p>\n", ""),
    ("Alpha", "wordpresshx_admin", "<p>Own <b>words</b></p>\n", "jam"),
]


def check_parts(site, rest: Rest, seed: dict[str, object]) -> dict[str, int]:
    """The author, the excerpt and the image of `with`, in a route and in a block, and what they cost."""
    ids, image = seed["ids"], seed["image"]
    uploads = f"{seed['home']}/wp-content/uploads/2026/01"
    status, answer, headers = rest.get("/cards", "visitor")
    require(status == 200, f"/cards: {status} {answer!r}")
    seen = [(card["title"], card["author"], card["excerpt"], card["image"], card["alt"], card["size"]) for card in answer["cards"]]
    expected = [
        (title, author, excerpt, *((f"{uploads}/jam-300x200.jpg", "A jar of jam", "300x200") if shown else ("none", "", "")))
        for title, author, excerpt, shown in CARDS
    ]
    require(seen == expected, f"/cards:\n  actual:   {seen!r}\n  expected: {expected!r}")
    # The same through core's own REST API. It hides a protected excerpt as "", and names the file that is no image.
    for card in answer["cards"]:
        status, core, _headers = rest.core(f"/wp/v2/task_board_task/{ids[card['title']]}", "visitor")
        require(status == 200, f"core REST of {card['title']}: {status} {core!r}")
        want = {
            "authorId": core["author"],
            "menuOrder": core["menu_order"],
            "modified": core["modified_gmt"] + "Z",
            "excerpt": "none" if core["excerpt"]["protected"] else core["excerpt"]["rendered"],
            "imageId": 0 if card["title"] == "beta" else core["featured_media"],
            "parentId": 0,
        }
        require({key: card[key] for key in want} == want, f"{card['title']}: core REST gives {want!r}, the typed read {card!r}")
    require([card["imageId"] for card in answer["cards"] if card["title"] == "Alpha"] == [image], f"the image of Alpha: {answer!r}")
    # The password hides the excerpt from an administrator too, who may edit the post: it was not given.
    status, hidden, _headers = rest.get("/cards", "wordpresshx_admin", {"per_page": "1"})
    require(status == 200 and hidden["cards"][0]["excerpt"] == "none", f"the protected excerpt for an administrator: {status} {hidden!r}")

    # Two tasks (Delta and Gamma: a user who is gone, one who is not, a text to render, an image), and all six.
    two = rest.get("/cards", "visitor", {"per_page": "2", "page": "2"})
    require([card["title"] for card in two[1]["cards"]] == ["Delta", "Gamma"], f"two cards: {two[1]!r}")
    counts = {"two cards": int(two[2]["X-WordPressHx-Queries"]), "six cards": int(headers["X-WordPressHx-Queries"])}
    require(counts["two cards"] == counts["six cards"], f"the parts of six posts ran more queries than those of two: {counts!r}")

    # The tasks of one author, and the pages below one page. No user has the ID 0, although Epsilon has no author. WP_Query would
    # read the author 0 as everybody, and a negative one as everybody but that author. For it, the parent -7 is the parent 7.
    author, other, editor = (rest.users[f"wordpresshx_{name}"]["id"] for name in ("author", "other", "editor"))
    for route, post_id, titles in (
        ("/by", author, ["beta"]),
        ("/by", other, ["Gamma"]),
        ("/by", editor, []),
        ("/by", 0, []),
        ("/by", -author, []),
        ("/below", ids["About page"], ["Team page", "History page"]),
        ("/below", 0, ["About page"]),
        ("/below", -ids["About page"], []),
    ):
        status, answer, _headers = rest.get(route, "visitor", {"id": str(post_id)})
        require((status, answer) == (200, {"titles": titles}), f"{route} {post_id}: {status} {answer!r}")

    # The page tree: Orphan's parent is a draft, so Orphan is at the top.
    status, answer, _headers = rest.get("/tree", "visitor")
    tree = [(row["title"], row["level"]) for row in answer] if status == 200 else answer
    require(tree == [("About page", 0), ("History page", 1), ("Team page", 1), ("Orphan page", 0)], f"/tree: {status} {tree!r}")

    # The block prints the <img> of WordPress as it is. wp_kses_post would take its srcset, and a phone would load the large file.
    rendered = probe(site, "cards")
    images = re.findall(r"<img [^>]*>", rendered["html"])
    require(len(images) == 2, f"the block shows {len(images)} images: {rendered['html']!r}")

    def settled(tag: str) -> str:
        """Without what WordPress decides from the number of images before this one."""
        return re.sub(r' (?:loading|fetchpriority)="[a-z]+"|(?<=sizes=")auto, ', "", tag)

    for tag in images:
        require(settled(tag) == settled(rendered["image"]), f"the block's image:\n  actual:   {tag}\n  expected: {rendered['image']}")
        srcset = re.search(r'srcset="([^"]*)"', tag)
        files = sorted(srcset.group(1).split(", ")) if srcset else []
        require(
            files == [f"{uploads}/jam-1024x683.jpg 1024w", f"{uploads}/jam-300x200.jpg 300w", f"{uploads}/jam.jpg 1600w"],
            f"the files of the block's image: {tag}",
        )
        require('decoding="async"' in tag and '(max-width: 300px) 100vw, 300px"' in tag, f"the attributes of the block's image: {tag}")
    require("<div><p>Own <b>words</b></p>\n</div>" in rendered["html"], f"the block's excerpts: {rendered['html']!r}")
    require("text of Lambda" not in rendered["html"], f"the block shows a protected text: {rendered['html']!r}")
    return counts


def check_chosen(site, rest: Rest, seed: dict[str, object]) -> dict[str, int]:
    """The lists by IDs, without some posts, of several statuses, and without pages. It adds twelve pages, so it runs after the page tree."""
    ids = seed["ids"]

    def text(*posts: object) -> str:
        return ",".join(str(ids.get(post, post)) for post in posts)

    def same(route: str, login: str, query: dict[str, str], expected: object) -> dict[str, str]:
        status, answer, headers = rest.get(route, login, query)
        require((status, answer) == (200, expected), f"{route} {query!r} as {login}: {status} {answer!r}, expected {expected!r}")
        return headers

    def found(*titles: str, total: int, pages: int) -> dict[str, object]:
        return {"titles": list(titles), "total": total, "pages": pages}

    # In the order given, each once. A draft, a post of another type, one in the trash, no post and no ID are left out; WordPress
    # would read the ID -beta as beta.
    many = text("Alpha", "Zeta draft", "Lambda secret", "News post", "Kappa trash", "Alpha", "Gamma", 0, f"-{ids['beta']}", 999999, "x")
    nothing = found(total=0, pages=0)
    for login in ("visitor", "wordpresshx_admin"):
        same("/chosen", login, {"ids": many}, found("Alpha", "Lambda secret", "Gamma", total=3, pages=1))
    same("/chosen", "visitor", {"ids": many, "exclude": text("Lambda secret", 0)}, found("Alpha", "Gamma", total=2, pages=1))
    # WordPress reads an empty post__in as no filter, and would give all six.
    for query in ({"ids": ""}, {"ids": "0"}, {"ids": text("beta"), "exclude": text("beta")}, {"ids": text("Zeta draft")}):
        same("/chosen", "visitor", query, nothing)
    same("/others", "visitor", {"ids": text("beta", "Epsilon")}, {"titles": ["Lambda secret", "Delta", "Gamma", "Alpha"]})
    for all_ids in ("", f"-{ids['beta']}", text("Zeta draft")):
        same("/others", "visitor", {"ids": all_ids}, {"titles": PUBLISHED})

    # Drafts and pending posts: a user's own, and for an editor everybody's.
    same("/open", "visitor", {}, nothing)
    same("/open", "wordpresshx_subscriber", {}, nothing)
    same("/open", "wordpresshx_author", {}, found("Theta pending", "Zeta draft", total=2, pages=1))
    same("/open", "wordpresshx_other", {}, found("Mu draft", total=1, pages=1))
    same("/open", "wordpresshx_editor", {}, found("Theta pending", "Nu orphan", "Mu draft", "Zeta draft", total=4, pages=1))
    # The published posts of everybody, with the drafts and private posts that the user may read. The total counts no other.
    lambda_, *older = PUBLISHED
    own = [lambda_, "Zeta draft", *older]
    everybody = [lambda_, "Eta private", "Nu orphan", "Mu draft", "Zeta draft", *older]
    same("/mixed", "visitor", {}, found(*PUBLISHED, total=6, pages=1))
    same("/mixed", "wordpresshx_subscriber", {}, found(*PUBLISHED, total=6, pages=1))
    same("/mixed", "wordpresshx_author", {}, found(*own, total=7, pages=1))
    same("/mixed", "wordpresshx_author", {"per_page": "2", "page": "2"}, found(*own[2:4], total=7, pages=4))
    same("/mixed", "wordpresshx_author", {"per_page": "2", "page": "9"}, found(total=7, pages=4))
    same("/mixed", "wordpresshx_other", {}, found(lambda_, "Eta private", "Mu draft", *older, total=8, pages=1))
    same("/mixed", "wordpresshx_editor", {}, found(*everybody, total=10, pages=1))
    # Another plugin asks for the pending and scheduled posts too: neither the posts nor the total have more.
    same("/mixed", "wordpresshx_author", {"every_status": "1"}, found(*own, total=7, pages=1))
    same("/mixed", "wordpresshx_other", {"every_status": "1"}, found(lambda_, "Eta private", "Mu draft", *older, total=8, pages=1))
    same("/mixed", "wordpresshx_editor", {"every_status": "1"}, found(*everybody, total=10, pages=1))
    # A list of one status has only this status, although an editor may read all of them.
    four = {"ids": text("Lambda secret", "Epsilon", "Delta", "Gamma"), "every_status": "1"}
    same("/others", "wordpresshx_editor", four, {"titles": ["beta", "Alpha"]})
    # Another plugin suppresses the filters, and with them the condition for several statuses: no post, and no count of hidden ones.
    same("/mixed", "wordpresshx_author", {"no_filters": "1"}, nothing)
    same("/mixed", "wordpresshx_author", {"no_filters": "1", "per_page": "2", "page": "9"}, nothing)
    same("/mixed", "visitor", {"no_filters": "1"}, found(*PUBLISHED, total=6, pages=1))
    # Core's own REST API gives an editor the same ten.
    status, core, _headers = rest.core("/wp/v2/task_board_task", "wordpresshx_editor", {"status": "publish,draft,private", "context": "edit"})
    require(status == 200 and sorted(task["title"]["raw"] for task in core) == sorted(everybody), f"core REST of three statuses: {status} {core!r}")
    same("/hidden", "visitor", {}, {"titles": ["Eta private", "Nu orphan", "Mu draft", "Zeta draft"]})

    # Twelve pages below Team page, the first with the highest menu order.
    children = probe(site, "children", str(ids["Team page"]))
    titles = [f"Child {number:02}" for number in range(1, 13)]
    require(list(children) == titles, f"the pages below: {children!r}")
    below = {"id": str(ids["Team page"])}
    same("/children", "visitor", below, {"titles": titles[::-1]})
    same("/children", "visitor", {**below, "small_pages": "1"}, {"titles": titles[::-1]})
    given = lambda names: {"ids": ",".join(str(children[name]) for name in names)}  # noqa: E731
    twelve = same("/chosen-pages", "visitor", given(titles), {"titles": titles})
    same("/chosen-pages", "visitor", {**given(titles), "small_pages": "1"}, {"titles": titles})
    two = same("/chosen-pages", "visitor", given(titles[:2]), {"titles": titles[:2]})
    counts = {"two IDs": int(two["X-WordPressHx-Queries"]), "twelve IDs": int(twelve["X-WordPressHx-Queries"])}
    require(counts["two IDs"] == counts["twelve IDs"], f"twelve IDs ran more queries than two: {counts!r}")
    return counts


class ShownItems(html.parser.HTMLParser):
    """The text and the attributes of each `<li>`, as a browser reads them: character references decoded."""

    def __init__(self) -> None:
        super().__init__(convert_charrefs=True)
        self.items: list[dict[str, object]] = []

    def handle_starttag(self, tag: str, attrs: list[tuple[str, str | None]]) -> None:
        if tag == "li":
            self.items.append({"attributes": dict(attrs), "text": ""})

    def handle_data(self, data: str) -> None:
        if self.items:
            self.items[-1]["text"] = str(self.items[-1]["text"]) + data


def check_stored_text(site, rest: Rest) -> int:
    """Text that WordPress stores as HTML, read by the typed reads, printed by server HXX and answered by a route.

    It runs after the other checks: its two published tasks would change their lists.
    """
    # The editor creates the topic through core REST. WordPress filters every term name on save
    # (the pre_term_name filters: sanitize_text_field, wp_filter_kses, _wp_specialchars), which
    # writes the bare & as &amp;.
    status, topic, _headers = rest.core("/wp/v2/task_board_topic", "wordpresshx_editor", body={"name": "Fish & Chips"})
    require(status == 201, f"the editor's topic: {status} {topic!r}")
    stored_topic = {"id": topic["id"], "name": "Fish &amp; Chips", "slug": "fish-chips", "parentId": 0}
    status, core_topic, _headers = rest.core(f"/wp/v2/task_board_topic/{topic['id']}", "visitor")
    require(
        status == 200 and {key: core_topic["parent" if key == "parentId" else key] for key in stored_topic} == stored_topic,
        f"core REST gives the topic {status} {core_topic!r}, expected {stored_topic!r}",
    )
    # (user, typed title, stored title, core REST's rendered title). The author may not post
    # unfiltered HTML, so WordPress filters the title with KSES, which writes the bare & as &amp;;
    # the editor may, and the title is stored as typed. The rendered title is the stored one after
    # the_title: wptexturize writes the apostrophe as &#8217; and a bare & as &#038;. The typed
    # reads give the stored title, which is core REST's `raw` (edit context).
    tasks = [
        ("wordpresshx_editor", "Bo's Fish & Chips", "Bo's Fish & Chips", "Bo&#8217;s Fish &#038; Chips"),
        ("wordpresshx_author", "Jo's Fish & Chips", "Jo's Fish &amp; Chips", "Jo&#8217;s Fish &amp; Chips"),
    ]
    ids = {}
    for login, typed, stored, rendered in tasks:
        status, created, _headers = rest.core(
            "/wp/v2/task_board_task", login, body={"title": typed, "status": "publish", "task_board_topic": [topic["id"]]}
        )
        require(status == 201, f"{login}'s task: {status} {created!r}")
        ids[login] = created["id"]
        status, core, _headers = rest.core(f"/wp/v2/task_board_task/{created['id']}", "wordpresshx_editor", {"context": "edit"})
        require(
            status == 200 and core["title"] == {"raw": stored, "rendered": rendered},
            f"core REST gives {login}'s title {status} {core!r}, expected raw {stored!r} and rendered {rendered!r}",
        )
        # A route's answer is JSON text: the stored title and topic name, as core REST's `raw` and `name`.
        status, answer, _headers = rest.get(f"/tasks/{created['id']}", "visitor")
        seen = {key: answer[key] for key in ("title", "topics", "labels")} if status == 200 else answer
        require(
            status == 200 and seen == {"title": stored, "topics": [stored_topic], "labels": []},
            f"/tasks for {login}'s task: {status} {seen!r}",
        )
    # The block, as WordPress renders it in a post's content for a visitor: esc_html and esc_attr
    # write & ' as &amp; &#039;, and keep the stored &amp;, so both titles print the same markup.
    # The root element gets core's generated class after its own (the block wrapper attributes).
    rendered = probe(site, "render", "fish-chips")
    expected_items = "".join(
        f'<li data-title="{title}" title="Fish &amp; Chips">{title} <small>Fish &amp; Chips</small></li>'
        for title in ("Bo&#039;s Fish &amp; Chips", "Jo&#039;s Fish &amp; Chips")
    )
    expected_html = f'<ul class="task-board-recent wp-block-task-board-recent">{expected_items}</ul>'
    require(rendered == {"html": expected_html}, f"the block rendered:\n  actual:   {rendered!r}\n  expected: {expected_html!r}")
    # What a browser shows from that markup is what the users typed, never a literal &amp;.
    shown = ShownItems()
    shown.feed(str(rendered["html"]))
    shown.close()
    typed_items = [
        {"attributes": {"data-title": typed, "title": "Fish & Chips"}, "text": f"{typed} Fish & Chips"}
        for typed in ("Bo's Fish & Chips", "Jo's Fish & Chips")
    ]
    require(shown.items == typed_items, f"a browser shows {shown.items!r}, expected {typed_items!r}")
    return len(tasks) * 2 + 3


def exercise(site, plugin: Path, scratch: Path) -> dict[str, object]:
    install = site.php("/opt/wordpresshx/install.php")
    require(install == {"freshInstall": True, "installed": True, "seed": "sdk-090"}, f"unexpected install: {install!r}")
    site.copy(plugin, f"/var/www/html/wp-content/plugins/{SLUG}")
    site.copy(ROOT / "compiler/wordpress/runtime/activate-plugin.php", "/opt/wordpresshx/activate-plugin.php")
    site.copy(ROOT / "scripts/scaffold/plugin-queries-wordpress.php", PROBE)
    mu_plugin = scratch / "wordpresshx-queries-lane.php"
    mu_plugin.write_text(MU_PLUGIN, encoding="utf-8")
    run([*site.compose, "exec", "--no-TTY", "wordpress-mysql", "mkdir", "-p", "/var/www/html/wp-content/mu-plugins"])
    site.copy(mu_plugin, "/var/www/html/wp-content/mu-plugins/wordpresshx-queries-lane.php")
    users = probe(site, "prepare")
    activation = site.php("/opt/wordpresshx/activate-plugin.php", PLUGIN, BOOTSTRAP)
    require(
        activation.get("active") is True and activation.get("booted") is True and activation.get("error") is None
        and activation.get("outputBytes") == 0,
        f"plugin did not activate cleanly: {activation!r}",
    )
    seed = probe(site, "seed")
    # 3 + 3 + 2 + 1 + 3 rows of the _task_board_ keys through update_post_meta, and 4 written straight into the table.
    require(seed["storedRows"] == 16, f"unexpected seeded meta rows: {seed!r}")
    rest = Rest(f"http://127.0.0.1:{site.port()}", users)
    lists = check_lists(site, rest)
    reads = check_reads(site, rest, seed)
    counts = check_query_counts(rest)
    counts.update(check_parts(site, rest, seed))
    counts.update(check_chosen(site, rest, seed))
    stored_text = check_stored_text(site, rest)
    return {"wordpress": "7.0", "lists": lists, "reads": reads, "listQueries": counts, "storedText": stored_text}


def main() -> None:
    if len(sys.argv) != 2:
        raise SystemExit("usage: test-plugin-queries.py <compiled-wphx-runtime>")
    shared_runtime = Path(sys.argv[1])
    with tempfile.TemporaryDirectory(prefix="wordpresshx-queries-") as raw:
        runtime_root = plugin_blocks.private_runtime(shared_runtime, Path(raw))
        projects = Path(raw) / "projects"
        projects.mkdir()
        plugin = build_plugin(runtime_root, projects)
        with settings_lane.WordPressSite(f"wordpresshx-queries-{Path(raw).name[-8:].lower()}") as site:
            result = exercise(site, plugin, Path(raw))
    print(json.dumps(result, sort_keys=True))


if __name__ == "__main__":
    main()
