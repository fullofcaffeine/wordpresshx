"""The reads of Posts for code without a user, and of a post's content, in WordPress 7.0; a part of test-plugin-content.py.

A second Haxe-only plugin, on the same site, holds an import as a plugin author writes it, one route that gives every
read of one post to whoever asks, one that appends to a post, and a settings page that prints rendered content. A route
that a visitor calls runs without a user, as a cron job does. Every expected value is written by hand from the rules of
WordPress 7.0: map_meta_cap for read_post and edit_post, post_password_required, and the REST posts controller's
content.raw, content.rendered and protected.

The checks:

- the import runs twice: the first run creates each post as a draft, the second changes the same posts, also while another
  plugin hides posts from queries and when the status of a post has changed;
- each read of a draft, a pending, a scheduled, a private, a published, a password-protected and a trashed post, for an
  editor, the author, another contributor, a subscriber and a visitor;
- the stored content after an append keeps quotes, backslashes, block comments and escapes in them, byte for byte;
- the rendered content is what core's REST API gives, also inside the content of another post, and ends when a post shows
  itself, or ten posts show each other;
- a block that shows a post prints it as the post's own page does: an embedded video, a plugin's form, an inline SVG, and a
  post by an author whose scripts WordPress took out. A text that the loader made by hand or took from an option, a post
  without a page of its own, the settings page, core's REST answer and the editor's preview are filtered by wp_kses_post;
- an edit link follows the current user's permission on each status. Links in the administrator's settings page open
  the editor for that recipe at the site root and below /blog/. A filter can change the link before the loader checks it;
- a block's links come from a post, whose permalink another plugin may filter, and from an attribute, which any author
  writes: a URL that the rule for links refuses is an empty link, which the page reports once, and the rest of the block stays;
- each protection, taken out of the compiled plugin, lets through what it stops (UNPROTECTED).
"""

from __future__ import annotations

import json
import re
import subprocess
import urllib.error
import urllib.parse
import urllib.request
from collections.abc import Callable
from importlib import import_module
from pathlib import Path

settings_lane = import_module("test-plugin-settings")

SLUG = "recipe-box"
ITEM = "recipe_box_item"

SITE = """package recipe.box;

import recipe.box.editor.ReaderEditor;
import recipe.box.markup.LinksView;
import recipe.box.markup.ReaderView;
import recipe.box.markup.Shelf;
import wordpresshx.WordPress;

/** Recipes that an import keeps up to date. */
final class Site {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Item, {sanitize: {number: Items.cleanNumber}, auth: {number: ManageOptions}})],
		blocks: [
			Blocks.dynamicBlock(Reader, {
				title: "Reader",
				category: Widgets,
				edit: ReaderEditor.edit,
				load: Items.reader,
				render: ReaderView.render
			}),
			Blocks.dynamicBlock(Links, {
				title: "Links",
				category: Widgets,
				edit: ReaderEditor.links,
				load: Items.links,
				render: LinksView.render
			})
		],
		settings: [SettingsPage.of(ShelfSettings, {intro: Shelf.intro, load: Items.shelf})],
		routes: [
			Rest.post("/import", Public, RecipeImport.run),
			Rest.post("/items/{id}", Public, Items.read),
			Rest.get("/rendered/{id}", Public, Items.rendered),
			Rest.post("/append/{id}", Public, Items.append),
			Rest.get("/filed", Public, Items.filed)
		]
	});
}
"""

ITEM_SOURCE = """package recipe.box;

/** A recipe, the post type `recipe_box_item`. */
@:structInit final class Item {
	/** The recipe's number in the file that the import reads. */
	public final number = "";
}
"""

IMPORT_SOURCE = """package recipe.box;

import wordpresshx.api.Posts;

/** One row of the file. */
typedef Row = {
	final number:String;
	final title:String;
	final text:String;
}

typedef Rows = {
	final rows:Array<Row>;
}

typedef Imported = {
	final created:Int;
	final updated:Int;
	final failed:Int;
}

/** The import, as a plugin author writes it for a cron job. */
final class RecipeImport {
	/** Each row changes the recipe that an earlier run made of it, or makes one. */
	public static function run(body:Rows):Imported {
		var created = 0;
		var updated = 0;
		var failed = 0;
		for (row in body.rows) {
			final known = Posts.findWithoutPermissionCheck(Item, {meta: {number: row.number}});
			if (known == null) {
				switch Posts.createWithoutPermissionCheck(Item, {title: row.title, content: row.text, meta: {number: row.number}}) {
					case Created(_): created++;
					case Refused(_) | Failed(_): failed++;
				}
			} else {
				switch Posts.updateWithoutPermissionCheck(known, {title: row.title, content: row.text}) {
					case Updated(_): updated++;
					case Refused(_) | Failed(_): failed++;
				}
			}
		}
		return {created: created, updated: updated, failed: failed};
	}
}
"""

ITEMS_SOURCE = """package recipe.box;

import wordpresshx.api.PostDate;
import wordpresshx.api.PostOf;
import wordpresshx.api.Posts;
import wordpresshx.api.RenderedContent;
import wordpresshx.api.Terms;

typedef Asked = {
	final slug:String;
	final number:String;
}

typedef Added = {
	final text:String;
}

/** What each read gives for one recipe: its title or its content, `none` for null, and the number of drafts. */
typedef Given = {
	final find:String;
	final findUnchecked:String;
	final slug:String;
	final slugUnchecked:String;
	final number:String;
	final numberUnchecked:String;
	final drafts:Int;
	final draftsUnchecked:Int;
	final stored:String;
	final storedUnchecked:String;
	final rendered:String;
	final edit:String;
	final link:String;
	final page:String;
}

typedef Shown = {
	final content:RenderedContent;
}

/** Forges rendered content: a declaration of a PHP function that says so of any text, as code that keeps it in an option has. */
@:phpGlobal extern class Kept {
	static function get_option(name:String):RenderedContent;
}

/** Reads of recipes for the user who sends the request. */
final class Items {
	public static function cleanNumber(value:String):String {
		return StringTools.trim(value);
	}

	/** Every read of one recipe. */
	public static function read(id:Int, body:Asked):Given {
		// As code that kept the recipe from before: its content is asked for also when `find` gives none.
		final kept:PostOf<Item> = {
			id: id,
			status: Publish,
			title: "",
			slug: "",
			link: "",
			date: PostDate.none(),
			authorId: 0,
			parentId: 0,
			menuOrder: 0,
			modified: PostDate.none(),
			meta: {}
		};
		final found = Posts.findWithoutPermissionCheck(Item, id);
		final page = Posts.find(Page, {slug: "sample-page"});
		return {
			find: title(Posts.find(Item, id)),
			findUnchecked: title(found),
			slug: title(Posts.find(Item, {slug: body.slug})),
			slugUnchecked: title(Posts.findWithoutPermissionCheck(Item, {slug: body.slug})),
			number: title(Posts.find(Item, {meta: {number: body.number}})),
			numberUnchecked: title(Posts.findWithoutPermissionCheck(Item, {meta: {number: body.number}})),
			drafts: Posts.listWithTotal(Item, {status: Draft, meta: {number: body.number}}).total,
			draftsUnchecked: Posts.listWithoutPermissionCheck(Item, {status: Draft, meta: {number: body.number}}).length,
			stored: Posts.storedContent(kept) ?? "none",
			storedUnchecked: Posts.storedContentWithoutPermissionCheck(kept) ?? "none",
			rendered: Posts.renderedContent(kept) == null ? "none" : "some",
			edit: Posts.editUrl(kept),
			link: found == null ? "" : found.link,
			page: page == null ? "" : page.link
		};
	}

	static function title(item:Null<PostOf<Item>>):String {
		return item == null ? "none" : item.title;
	}

	public static function rendered(id:Int):Null<Shown> {
		final content = Posts.renderedContent(Posts.find(Item, id));
		return content == null ? null : {content: content};
	}

	/** Whether the text was added to the stored content of the recipe. */
	public static function append(id:Int, body:Added):{final added:Bool;} {
		final item = Posts.find(Item, id);
		final text = Posts.storedContent(item);
		return {added: text != null && Posts.update(item, {content: text + body.text}).match(Updated(_))};
	}

	/** The published posts of WordPress in its category `jam`, each with its tags. */
	public static function filed():Array<String> {
		return [
			for (post in Posts.list(Post, {term: {taxonomy: Category, slug: "jam"}}))
				post.title + ":" + [for (tag in Terms.forPost(Tag, post) ?? []) tag.slug].join(",")
		];
	}

	/** One recipe for the block. `source` says where its content comes from; only `post` is what WordPress rendered. */
	public static function reader(block:Reader):Shelved {
		final item = Posts.find(Item, block.post);
		final content = Posts.renderedContent(item) ?? Posts.noContent();
		return {
			title: item == null ? "none" : item.title,
			content: switch block.source {
				case "post": content;
				case "option": Kept.get_option("recipe_box_kept");
				case _: cast(Std.string(content) + block.source);
			}
		};
	}

	/** A recipe's own link and the one that the block's author wrote, neither of them checked here. */
	public static function links(block:Links):Array<Linked> {
		final item = Posts.find(Item, block.post);
		return [
			{title: item == null ? "none" : item.title, link: item == null ? "" : item.link},
			{title: "Source", link: block.source}
		];
	}

	/** The published recipes, for the settings page. */
	public static function shelf():Array<ShelfEntry> {
		return [
			for (item in Posts.list(Item, {search: "Shelf", order: Asc}))
				{title: item.title, content: Posts.renderedContent(item) ?? Posts.noContent(), edit: Posts.editUrl(item)}
		];
	}
}
"""

SHELVED_SOURCE = """package recipe.box;

import wordpresshx.api.RenderedContent;

/** One recipe as the settings page shows it. */
typedef Shelved = {
	final title:String;
	final content:RenderedContent;
}
"""

LINKS_SOURCE = """package recipe.box;

/** A block that links to one recipe and to the page that it came from. */
@:structInit final class Links {
	public final post = 0;
	public final source = "";
}
"""

LINKED_SOURCE = """package recipe.box;

import wordpress.hx.output.ValidatedUrl;

/** One link of the block. */
typedef Linked = {
	final title:String;
	final link:ValidatedUrl;
}
"""

LINKS_VIEW_SOURCE = """package recipe.box.markup;

import recipe.box.Linked;
import recipe.box.Links;
import wordpress.hx.hxx.ServerMarkup;

final class LinksView {
	public static function render(block:Links, items:Array<Linked>):ServerMarkup {
		return <ul><for {item in items}><li><a href={item.link}>{item.title}</a><img src={item.link} alt=""/></li></for></ul>;
	}
}
"""

READER_SOURCE = """package recipe.box;

/** A block that shows one recipe. */
@:structInit final class Reader {
	public final post = 0;
	public final source = "post";
}
"""

READER_EDITOR_SOURCE = """package recipe.box.editor;

final class ReaderEditor {
	public static function edit(props:EditProps<Reader>):BrowserNode {
		return <div {...BlockProps.edit({})}>{props.attributes.post}</div>;
	}

	public static function links(props:EditProps<Links>):BrowserNode {
		return <div {...BlockProps.edit({})}>{props.attributes.source}</div>;
	}
}
"""

READER_VIEW_SOURCE = """package recipe.box.markup;

import recipe.box.Reader;
import recipe.box.Shelved;
import wordpress.hx.hxx.ServerMarkup;

final class ReaderView {
	public static function render(block:Reader, item:Shelved):ServerMarkup {
		return <section title={item.title}>{item.content}</section>;
	}
}
"""

SETTINGS_SOURCE = """package recipe.box;

@:structInit final class ShelfSettings {
	public final heading = "Shelf";
}
"""

SHELF_ENTRY = """package recipe.box;

import wordpress.hx.output.ValidatedUrl;
import wordpresshx.api.RenderedContent;

/** A recipe with its edit link for the administrator. */
typedef ShelfEntry = {
	final title:String;
	final content:RenderedContent;
	final edit:ValidatedUrl;
}
"""

SHELF_SOURCE = """package recipe.box.markup;

import recipe.box.ShelfEntry;
import recipe.box.ShelfSettings;
import wordpress.hx.hxx.ServerMarkup;

/** The settings page's intro: the recipes with their rendered content. */
final class Shelf {
	public static function intro(settings:ShelfSettings, items:Array<ShelfEntry>):ServerMarkup {
		return <div id="shelf"><for {item in items}><section title={item.title}>{item.content}<a href={item.edit}>Edit</a></section></for></div>;
	}
}
"""

SOURCES = {
    "Site.hx": SITE,
    "Item.hx": ITEM_SOURCE,
    "RecipeImport.hx": IMPORT_SOURCE,
    "Items.hx": ITEMS_SOURCE,
    "Shelved.hx": SHELVED_SOURCE,
    "ShelfSettings.hx": SETTINGS_SOURCE,
    "ShelfEntry.hx": SHELF_ENTRY,
    "markup/Shelf.hx": SHELF_SOURCE,
    "Links.hx": LINKS_SOURCE,
    "Linked.hx": LINKED_SOURCE,
    "markup/LinksView.hx": LINKS_VIEW_SOURCE,
    "Reader.hx": READER_SOURCE,
    "editor/ReaderEditor.hx": READER_EDITOR_SOURCE,
    "markup/ReaderView.hx": READER_VIEW_SOURCE,
}

# Test harness only: a shortcode that shows a recipe inside the content of another, as a block that shows posts does, and
# what other plugins do to the queries of a request that asks for it. The form is what a form plugin prints for its shortcode.
MU_PLUGIN = """<?php
foreach ( array( 'private/wordpresshx/runtime/wphx_internal/*/wordpresshx/api/_php/Php*.php', 'includes/PrivateBridge.php' ) as $files ) {
	foreach ( glob( WP_PLUGIN_DIR . '/recipe-box/' . $files ) as $file ) {
		function_exists( 'opcache_invalidate' ) && opcache_invalidate( $file, true );
	}
}
add_shortcode(
	'recipe',
	static function ( $attributes ) {
		static $depth = 0;
		if ( $depth > 2 ) {
			return 'too deep';
		}
		++$depth;
		$answer = rest_do_request( new WP_REST_Request( 'GET', '/recipe-box/v1/rendered/' . $attributes['id'] ) )->get_data();
		--$depth;
		return '[' . trim( $answer['content'] ?? 'none' ) . '] in ' . get_the_ID() . ';';
	}
);
add_shortcode( 'signup', static fn() => '<form method="post"><input type="email" name="mail"><script>window.signup = 1;</script></form>' );
// A plugin can change a raw edit URL before the settings page's loader hands it to markup.
if ( isset( $_GET['move_recipe_edits'] ) ) {
	add_filter( 'get_edit_post_link', static fn( $link, $id, $context ) => 'raw' === $context && 'recipe_box_item' === get_post_type( $id ) ? '//other.test/edit' : $link, 10, 3 );
}
// What the check of a block's links reports, at the end of the page.
add_action(
	'doing_it_wrong_run',
	static function ( $function, $message ) {
		if ( 'checked_url' === substr( $function, -11 ) ) {
			$GLOBALS['link_reports'][] = $message;
		}
	},
	10,
	2
);
add_action(
	'wp_footer',
	static function () {
		echo '<!--link reports ' . json_encode( $GLOBALS['link_reports'] ?? array() ) . '-->';
	}
);
switch ( $_SERVER['HTTP_X_LANE'] ?? '' ) {
	case 'seed':
		// The answer of the video site, as WordPress keeps it in the post after it asked for it; and a text in an option.
		add_action(
			'wp_loaded',
			static function () {
				$url = 'https://www.youtube.com/watch?v=aqz-KE-bpKQ';
				$key = md5( $url . serialize( wp_embed_defaults( $url ) ) );
				update_post_meta( (int) $_SERVER['HTTP_X_POST'], '_oembed_' . $key, '<iframe title="Jam" src="https://www.youtube.com/embed/aqz-KE-bpKQ?feature=oembed" allowfullscreen></iframe>' );
				update_post_meta( (int) $_SERVER['HTTP_X_POST'], '_oembed_time_' . $key, time() );
				update_option( 'recipe_box_kept', '<p>kept</p><script>alert(2)</script>' );
			}
		);
		break;
	case 'no-page':
		// Recipes without a page of their own, as a plugin that keeps messages from visitors has them.
		add_filter( 'is_post_type_viewable', static fn( $viewable, $type ) => 'recipe_box_item' !== $type->name && $viewable, 10, 2 );
		break;
	case 'moves-links':
		// A plugin that changes the links to recipes.
		add_filter( 'post_type_link', static fn() => '//other.test/x' );
		break;
	case 'hides-posts':
		// A plugin that shows each user only some posts, as one for several languages does.
		add_filter( 'posts_where', static fn( $where ) => $where . ' AND 1 = 0' );
		break;
	case 'any-status':
		// A plugin that shows its own statuses in every query.
		add_action(
			'pre_get_posts',
			static function ( $query ) {
				$query->set( 'post_status', array( 'publish', 'draft', 'private' ) );
			}
		);
		break;
	case 'no-condition':
		// A plugin that writes its own conditions into every query.
		add_action(
			'pre_get_posts',
			static function ( $query ) {
				$query->set( 'meta_query', array() );
			}
		);
		break;
}
"""


def run(arguments: list[str]) -> subprocess.CompletedProcess[str]:
    return subprocess.run(arguments, text=True, capture_output=True, check=True)


def require(condition: bool, message: str) -> None:
    if not condition:
        raise SystemExit(message)


def build(runtime_root: Path, parent: Path, slug: str = SLUG, sources: dict[str, str] = SOURCES) -> Path:
    cli = ["node", str(runtime_root.resolve() / "index.js")]
    run([*cli, "new", "plugin", slug, "--project", str(parent), "--json"])
    project = parent / slug
    for name, source in sources.items():
        path = project / "src" / slug.replace("-", "/") / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(source, encoding="utf-8")
    result = subprocess.run([*cli, "build", "--project", str(project), "--json"], text=True, capture_output=True, check=False)
    require(result.returncode == 0, f"wphx build of {slug} failed ({result.returncode}):\n{result.stdout}\n{result.stderr}")
    return project / "build/wordpress" / slug


def without(site, plugin: Path, scratch: Path, file: str, check: str, weaker: str, times: int, use: Callable[[], object]) -> object:
    """What `use` gives on the plugin with a copy of `file` without `check`."""
    matching = list(plugin.rglob(file))
    require(len(matching) == 1, f"the plugin has {len(matching)} files {file}")
    copy = scratch / "weaker.php"
    text, count = re.subn(check, lambda _match: weaker, matching[0].read_text(encoding="utf-8"))
    require(count == times, f"{file} holds {check} {count} times")
    copy.write_text(text, encoding="utf-8")
    target = f"/var/www/html/wp-content/plugins/{plugin.name}/{matching[0].relative_to(plugin)}"
    site.copy(copy, target)
    try:
        return use()
    finally:
        site.copy(matching[0], target)


# A text with what a write or a print can lose or change: quotes, backslashes, a block comment with an escape in it (as the
# editor stores a `--` or a quote in an attribute), and markup that a post may not hold unless an administrator wrote it.
BLOCKS = (
    '<!-- wp:recipe/step {"note":"a \\u002d\\u002d \\u0022b\\u0022 C:\\u005cnew"} -->\n'
    "<p class=\"step\">Stir 'gently' \\ \"slowly\"</p>\n<!-- /wp:recipe/step -->"
)
# WordPress writes `\\` in a block comment as `\u005c` when it filters a post, so only an administrator's text keeps this one.
OWN = '<!-- wp:recipe/note {"path":"C:\\\\new"} /-->'
ADDED = '\n\n<!-- wp:paragraph -->\n<p>O\'Brien\\\'s "24\\" </p>\n<!-- /wp:paragraph -->'
UNSAFE = '<iframe src="https://example.org"></iframe><script>alert(1)</script>'
EMBED = "<p>Jam &amp; tea</p>" + UNSAFE
PASSWORD = "open sesame"

ROLES = ("editor", "writer", "other", "subscriber", None)
# Who may read a post of each status, and who may read its stored content, by map_meta_cap in WordPress 7.0: the author is
# `writer`, a contributor. Everybody reads a published post. The author reads their own post of any status; for a draft, a
# pending and a scheduled post anyone else needs the right to edit it, for a private one read_private_posts. A contributor
# may not edit their own post once it is published or scheduled.
MAY = {
    "draft": (("editor", "writer"), ("editor", "writer")),
    "pending": (("editor", "writer"), ("editor", "writer")),
    "future": (("editor", "writer"), ("editor",)),
    "private": (("editor", "writer"), ("editor", "writer")),
    "publish": (ROLES, ("editor",)),
}

READS = "PhpTypedReads.php"
CONTENT = "PhpPostContent.php"


def check(site, plugin: Path, scratch: Path, users: dict[str, dict[str, object]], rest, browser) -> dict[str, object]:
    """Every check above; `rest` asks the REST API as a user, and `browser` is an administrator's."""
    base_url = f"http://127.0.0.1:{site.port()}"
    core = f"/wp/v2/{ITEM}"
    admin = users["administrator"]

    def ask(user: str | None, path: str, body: object = None, lane: str = "", method: str = "POST") -> object:
        status, answer = rest(base_url, method, f"/{SLUG}/v1/{path}", user and users[user], body, lane)
        require(status == 200, f"{path} answered {status}: {answer!r}")
        return answer

    def create(author: str = "administrator", **fields: object) -> int:
        """A new recipe of `author`, with the fields that an administrator then gives it."""
        status, created = rest(base_url, "POST", core, users[author], {"title": "new"})
        require(status == 201, f"creating a recipe answered {status}: {created!r}")
        status, saved = rest(base_url, "POST", f"{core}/{created['id']}", admin, fields)
        require(status == 200, f"writing {fields!r} answered {status}: {saved!r}")
        return created["id"]

    def raw(post: int) -> str:
        status, shown = rest(base_url, "GET", f"{core}/{post}?context=edit", admin)
        require(status == 200, f"reading {post} answered {status}: {shown!r}")
        return shown["content"]["raw"]

    def recipes() -> dict[int, tuple[str, str, str, str]]:
        """Every recipe that is there, with its number, status, title and content, as an administrator edits it."""
        query = "?context=edit&per_page=100&status=publish,future,draft,pending,private"
        status, listed = rest(base_url, "GET", core + query, admin)
        require(status == 200, f"listing the recipes answered {status}: {listed!r}")
        return {
            row["id"]: (row["meta"]["_recipe_box_number"], row["status"], row["title"]["raw"], row["content"]["raw"]) for row in listed
        }  # fmt: skip

    def same(got: object, wanted: object, what: str) -> None:
        require(got == wanted, f"{what}: {got!r}, not {wanted!r}")

    # The import, twice. WordPress filters what nobody writes (wp_filter_post_kses), so its rows hold allowed markup.
    rows = [{"number": number, "title": title, "text": BLOCKS} for number, title in (("A-17", "Soup"), ("a-17", "Bread"), ("0", "Stew"))]
    done = lambda created, updated: {"created": created, "updated": updated, "failed": 0}  # noqa: E731
    same(ask(None, "import", {"rows": rows}), done(3, 0), "the first import")
    first = recipes()
    same(sorted(first.values()), sorted((row["number"], "draft", row["title"], BLOCKS) for row in rows), "the imported recipes")
    changed = [{**row, "title": row["title"] + " again", "number": f" {row['number']} "} for row in rows]
    same(ask(None, "import", {"rows": changed}), done(0, 3), "the second import")
    second = recipes()
    same(sorted(second), sorted(first), "the recipes after the second import")
    same(sorted(row[2] for row in second.values()), ["Bread again", "Soup again", "Stew again"], "the changed titles")
    # An editor moved them on: the import finds them whatever their status, also when another plugin hides posts.
    for post, status in zip(sorted(first), ("publish", "private", "pending")):
        same(rest(base_url, "POST", f"{core}/{post}", admin, {"status": status})[0], 200, f"the status {status}")
    same(ask(None, "import", {"rows": rows}, "hides-posts"), done(0, 3), "the import while a plugin hides posts")
    same(sorted(recipes()), sorted(first), "the recipes after the third import")

    # Each read of a post of each status, for each user.
    posts = {}
    asked = {}
    for name in MAY:
        fields = {"date": "2037-01-01T00:00:00"} if name == "future" else {}
        posts[name] = create(
            "writer", title=name, slug=f"recipe-{name}", status=name, content=f"text of {name}",
            meta={"_recipe_box_number": f"n-{name}"}, **fields,
        )  # fmt: skip
        asked[name] = {"slug": f"recipe-{name}", "number": f"n-{name}"}
    for name, (readers, editors) in MAY.items():
        # Core gives a post that is not published the plain link, and a private one its own only to who may read it.
        for role in ROLES:
            plain = name in ("draft", "pending", "future") or (name == "private" and role not in readers)
            reads = role in readers
            same(
                ask(role, f"items/{posts[name]}", asked[name]),
                {
                    "find": name if reads else "none", "slug": name if reads else "none", "number": name if reads else "none",
                    "findUnchecked": name, "slugUnchecked": name, "numberUnchecked": name,
                    "drafts": 1 if name == "draft" and reads else 0, "draftsUnchecked": 1 if name == "draft" else 0,
                    "stored": f"text of {name}" if role in editors else "none", "storedUnchecked": f"text of {name}",
                    "rendered": "some" if reads else "none",
                    "edit": f"http://wordpresshx.test/wp-admin/post.php?post={posts[name]}&action=edit" if role in editors else "",
                    "link": f"http://wordpresshx.test/?post_type={ITEM}&p={posts[name]}" if plain else f"http://wordpresshx.test/item/recipe-{name}/",
                    "page": "http://wordpresshx.test/sample-page/",
                },
                f"the reads of a {name} recipe for {role}",
            )  # fmt: skip

    # A post with a password: its title is public, its stored text is for its editors, and its rendered content for who gave
    # the password, as in core's answer; an editor without it is no exception.
    locked = create(title="Shelf locked", status="publish", password=PASSWORD, content="<p>the secret</p>", meta={"_recipe_box_number": "locked"})
    status, shown = rest(base_url, "GET", f"{core}/{locked}", None)
    same((status, shown["content"]), (200, {"rendered": "", "protected": True}), "core's answer for the password")
    by_locked = {"slug": "shelf-locked", "number": "locked"}
    for role in ROLES:
        got = ask(role, f"items/{locked}", by_locked)
        same(
            (got["find"], got["stored"], got["storedUnchecked"], got["rendered"]),
            ("Shelf locked", "<p>the secret</p>" if role == "editor" else "none", "<p>the secret</p>", "none"),
            f"the reads of a recipe with a password for {role}",
        )
    data = urllib.parse.urlencode({"post_password": PASSWORD, "redirect_to": "http://wordpresshx.test/"}).encode()
    request = urllib.request.Request(base_url + "/wp-login.php?action=postpass", data=data, method="POST")
    try:
        with urllib.request.build_opener(NoRedirect).open(request, timeout=30) as response:
            raise SystemExit(f"the password form answered {response.status}")
    except urllib.error.HTTPError as answer:
        cookies = [value.partition(";")[0] for value in answer.headers.get_all("Set-Cookie", [])]
    cookie = next((value for value in cookies if value.startswith("wp-postpass_")), None)
    require(cookie is not None, f"the password form set the cookies {cookies!r}")
    request = urllib.request.Request(f"{base_url}/?rest_route=/{SLUG}/v1/rendered/{locked}", headers={"Cookie": cookie})
    with urllib.request.urlopen(request, timeout=30) as response:
        same(json.loads(response.read()), {"content": "<p>the secret</p>\n"}, "the content for a visitor with the password")

    # Nothing in the trash, and nothing by an empty key, although a recipe stores an empty number.
    trashed = create(title="gone", status="publish", content="gone", meta={"_recipe_box_number": "gone"})
    same(rest(base_url, "DELETE", f"{core}/{trashed}", admin)[0], 200, "moving a recipe to the trash")
    empty = create(title="No number", status="draft", meta={"_recipe_box_number": ""})
    for post, body in ((trashed, {"slug": "gone", "number": "gone"}), (0, {"slug": "", "number": "  "})):
        got = ask("editor", f"items/{post}", body)
        found = {name: got[name] for name in ("find", "findUnchecked", "slug", "slugUnchecked", "number", "numberUnchecked", "stored", "storedUnchecked", "rendered")}
        same(found, dict.fromkeys(found, "none"), f"the reads of {body}")
        same(got["edit"], "", f"no edit link for {post}")

    # An append reads the stored text and writes it back: nothing in it changes. Who may not edit the post gets none.
    text = BLOCKS + OWN + EMBED
    long = create("writer", title="Long", status="publish", content=text)
    same(raw(long), text, "the text as core stores it")
    for role, added in (("administrator", True), ("writer", False), (None, False)):
        same(ask(role, f"append/{long}", {"text": ADDED}), {"added": added}, f"an append for {role}")
    same(raw(long), text + ADDED, "the text after the append")
    same(ask("writer", f"append/{posts['draft']}", {"text": ADDED}), {"added": True}, "an append to the user's own draft")
    same(raw(posts["draft"]), "text of draft" + ADDED, "the draft after the append")

    # The rendered content is core's, and the content of a post that shows another and itself ends.
    status, shown = rest(base_url, "GET", f"{core}/{long}", None)
    same(ask(None, f"rendered/{long}", method="GET"), {"content": shown["content"]["rendered"]}, "the rendered content beside core's")
    inner = create(title="Inner", status="publish", content="inside")
    outer = create(title="Outer", status="publish", content="")
    codes = f'[recipe id="{inner}"][recipe id="{outer}"][recipe id="{posts["private"]}"][recipe id="{locked}"]'
    same(rest(base_url, "POST", f"{core}/{outer}", admin, {"content": codes})[0], 200, "writing the shortcodes")
    nested = f"<p>[<p>inside</p>] in {outer};[none] in {outer};[none] in {outer};[none] in {outer};</p>\n"
    same(ask(None, f"rendered/{outer}", method="GET"), {"content": nested}, "a recipe that shows others and itself")

    # Ten recipes that each show all ten: the first one shows its nine others, and those show none. Without a limit that is
    # almost a million renderings; the shortcode stops at the fourth level (MU_PLUGIN), for the copy without the limit.
    ten = [create(title=f"One of ten, {number}", status="publish") for number in range(10)]
    everyone = "".join(f'[recipe id="{post}"]' for post in ten)
    for post in ten:
        same(rest(base_url, "POST", f"{core}/{post}", admin, {"content": everyone})[0], 200, "writing ten shortcodes")
    shown = ask(None, f"rendered/{ten[0]}", method="GET")["content"]
    same((len(re.findall(r"\] in \d+;", shown)), "too deep" in shown), (10 + 9 * 10, False), "the recipes shown in one of ten that show each other")

    # WordPress's own categories and tags.
    terms = {}
    for taxonomy, name in (("categories", "Jam"), ("categories", "Tea"), ("tags", "Sweet"), ("tags", "Red")):
        status, term = rest(base_url, "POST", f"/wp/v2/{taxonomy}", admin, {"name": name})
        same(status, 201, f"creating the term {name}")
        terms[name] = term["id"]
    for title, category, tags in (("Plum", "Jam", ("Sweet", "Red")), ("Plain", "Jam", ()), ("Green", "Tea", ("Sweet",))):
        body = {"title": title, "status": "publish", "categories": [terms[category]], "tags": [terms[tag] for tag in tags]}
        same(rest(base_url, "POST", "/wp/v2/posts", admin, body)[0], 201, f"creating the post {title}")
    same(sorted(ask(None, "filed", method="GET")), ["Plain:", "Plum:red,sweet"], "the posts in a category")

    reader = check_reader(site, plugin, scratch, users, base_url, rest, create, cookie)

    # The settings page prints the content as HTML through wp_kses_post, whoever wrote it, and the title as text.
    opened = create(title="Shelf <b>open</b>", status="publish", content=EMBED)

    def shelf(admin_browser=browser, prefix: str = "", query: str = "") -> str:
        status, _location, html = admin_browser.request("GET", f"{prefix}/wp-admin/options-general.php?page={SLUG}{query}")
        printed = re.search('<div id="shelf">(.*?)</div>', html, re.DOTALL)
        require(status == 200 and printed is not None, f"the settings page answered {status} without the shelf")
        return printed.group(1)

    def expected_shelf(content: str, prefix: str = "", moved: bool = False) -> str:
        def edit(post: int) -> str:
            href = "" if moved else f"http://wordpresshx.test{prefix}/wp-admin/post.php?post={post}&#038;action=edit"
            return f'<a href="{href}">Edit</a>'

        return (
            f'<section title="Shelf locked">{edit(locked)}</section>'
            f'<section title="Shelf &lt;b&gt;open&lt;/b&gt;"><p>Jam &amp; tea</p>\n<p>{content}</p>\n{edit(opened)}</section>'
        )

    def check_edit(admin_browser, prefix: str) -> None:
        markup = shelf(admin_browser, prefix)
        same(markup, expected_shelf("alert(1)", prefix), f"the settings page below {prefix}/")
        href = re.findall(r'<a href="([^"]*)">Edit</a>', markup)[1]
        url = urllib.parse.urlsplit(href.replace("&#038;", "&"))
        status, _location, editor = admin_browser.request("GET", url.path + "?" + url.query)
        # WordPress 7.0 edit-form-blocks.php boots the editor with the actual post type and ID.
        require(
            status == 200 and f'wp.editPost.initializeEditor( \'editor\', "{ITEM}", {opened},' in editor,
            f"the edit link {href} answered {status} without the editor for recipe {opened}",
        )

    check_edit(browser, "")
    same(shelf(query="&move_recipe_edits=1"), expected_shelf("alert(1)", moved=True), "a filtered edit link the loader must refuse")
    site.copy(settings_lane.ROOT / "scripts/scaffold/plugin-settings-wordpress.php", "/opt/wordpresshx/plugin-settings-wordpress.php")
    with settings_lane.blog_admin(site) as blog:
        check_edit(blog, "/blog")

    # The list of drafts holds no private recipe, whatever another plugin made of the query.
    got = ask(None, f"items/{posts['private']}", asked["private"], "any-status")
    same(got["draftsUnchecked"], 0, "the drafts while a plugin changes the status of every query")

    # Each protection, taken out of the compiled plugin, lets its case through.
    def visitor(post: int, body: dict[str, str], *names: str, lane: str = "") -> Callable[[], object]:
        return lambda: [ask(None, f"items/{post}", body, lane)[name] for name in names]

    may_read = r'\\current_user_can\("read_post", \$post->id\)'
    unprotected = (
        ("read_post", READS, may_read, "true", visitor(posts["private"], asked["private"], "find", "slug", "number", "rendered"), ["private"] * 3 + ["some"]),
        ("edit_post", CONTENT, r'\\current_user_can\("edit_post", \$postId\)', "true", visitor(locked, by_locked, "stored"), ["<p>the secret</p>"]),
        ("the password", CONTENT, r"\\post_password_required\(\$postId\)", "false", visitor(locked, by_locked, "rendered"), ["some"]),
        (
            # The second of its four recipes, then rendered once more in it.
            "a post inside itself", CONTENT, r"PhpPostContent::\$rendering->indexOf\(\$postId\) !== -1", "false",
            lambda: ask(None, f"rendered/{outer}", method="GET")["content"].count(f" in {outer};"), 8,
        ),
        (
            "the limit on posts in each other", CONTENT, r"PhpPostContent::\$rendering->length >= 2", "false",
            lambda: "too deep" in ask(None, f"rendered/{ten[0]}", method="GET")["content"], True,
        ),
        (
            "the outer post", CONTENT, r'\$GLOBALS\["post"\] = \$outer;', "",
            lambda: f"] in {inner};" in ask(None, f"rendered/{outer}", method="GET")["content"], True,
        ),
        (
            "an empty key", READS, r'if \(\(\$slug === ""\) && [^{]*\{', "if (false) {",
            visitor(0, {"slug": "", "number": ""}, "numberUnchecked"), ["No number"],
        ),
        (
            "the status of an unchecked list", READS, r"\(\$statuses->indexOf\(\$post->status\) !== -1\)", "true",
            visitor(posts["private"], asked["private"], "draftsUnchecked", lane="any-status"), [1],
        ),
        ("the filter in the admin", "PrivateBridge.php", r"! \\is_admin\(\)", "true", shelf, expected_shelf(UNSAFE)),
    )  # fmt: skip
    for name, file, pattern, weaker, use, wanted in unprotected:
        same(without(site, plugin, scratch, file, pattern, weaker, 1, use), wanted, f"without {name}")

    # The two that keep the import from changing the wrong post, or from making each post again.
    one = lambda number: {"rows": [{"number": number, "title": "Wrong", "text": ""}]}  # noqa: E731
    same(ask(None, "import", one("B-1"), "no-condition"), done(1, 0), "a new row while a plugin changes every query")
    holds = r"\$values->indexOf\(PhpTypedReads::scalar\([^;]*?\)\) >= 0"
    wrong = without(site, plugin, scratch, READS, holds, "true", 1, lambda: ask(None, "import", one("B-2"), "no-condition"))
    same(wrong, done(0, 1), "without the check of the post's own number")
    filters = r'\$args\["suppress_filters"\] = \\boolval\(!\$checked\);'
    again = without(site, plugin, scratch, READS, filters, "", 1, lambda: ask(None, "import", one("A-17"), "hides-posts"))
    same(again, done(1, 0), "without suppress_filters")

    # Without the slashes that WordPress takes away again, an append loses the backslashes.
    without(site, plugin, scratch, "PhpTypedWrites.php", r"\\wp_slash\(\$content\)", "$content", 1, lambda: ask("administrator", f"append/{long}", {"text": ""}))
    same(raw(long), (text + ADDED).replace("\\\\", "\0").replace("\\", "").replace("\0", "\\"), "the text after an unslashed append")
    require(empty > 0, "no recipe without a number")
    return {
        "statuses": list(MAY),
        "reader": reader,
        "editScreens": ["/", "/blog/"],
        "withoutProtection": [name for name, *_ in unprotected] + ["the post's own number", "suppress_filters", "wp_slash"],
    }


VIDEO = "https://www.youtube.com/watch?v=aqz-KE-bpKQ"
IFRAME = '<iframe title="Jam" src="https://www.youtube.com/embed/aqz-KE-bpKQ?feature=oembed" allowfullscreen></iframe>'
FORM = '<form method="post"><input type="email" name="mail"><script>window.signup = 1;</script></form>'
SVG = '<svg viewBox="0 0 8 8" role="img"><path d="M0 0h8v8z"/></svg>'
# Each post's content between two words, so that its HTML can be found on any page, and a part that its own page must show.
SHOWN = {
    "video": (f'<!-- wp:embed {{"url":"{VIDEO}","type":"video","providerNameSlug":"youtube"}} -->\n<figure class="wp-block-embed">'
              f'<div class="wp-block-embed__wrapper">\n{VIDEO}\n</div></figure>\n<!-- /wp:embed -->', IFRAME),
    "form": ("<!-- wp:shortcode -->[signup]<!-- /wp:shortcode -->", FORM),
    "drawing": (f"<!-- wp:html -->{SVG}<!-- /wp:html -->", SVG),
}  # fmt: skip


def check_reader(site, plugin: Path, scratch: Path, users, base_url: str, rest, create, cookie: str) -> list[str]:
    """The block that shows a post, on a page of the site beside the post's own page, and where it is filtered."""

    def same(got: object, wanted: object, what: str) -> None:
        require(got == wanted, f"{what}: {got!r}, not {wanted!r}")

    def get(path: str, lane: str = "", post: int = 0, password: bool = False) -> str:
        headers = {"Host": "wordpresshx.test", "X-Lane": lane, "X-Post": str(post), **({"Cookie": cookie} if password else {})}
        with urllib.request.urlopen(urllib.request.Request(base_url + path, headers=headers), timeout=30) as response:
            return response.read().decode()

    def content(html: str) -> str | None:
        found = re.search("<p>FIRST</p>(.*)<p>LAST</p>", html, re.DOTALL)
        return found and found.group(1)

    def page(slug: str, post: int, source: str = "post") -> int:
        """A page of the site whose only content is the block."""
        block = json.dumps({"post": post, "source": source}).replace("<", "\\u003c").replace(">", "\\u003e")
        body = {"slug": slug, "title": slug, "status": "publish", "content": f"<!-- wp:recipe-box/reader {block} /-->"}
        status, made = rest(base_url, "POST", "/wp/v2/pages", users["administrator"], body)
        same(status, 201, f"creating the page {slug}")
        return made["id"]

    around = "<!-- wp:html --><p>FIRST</p><!-- /wp:html -->{}<!-- wp:html --><p>LAST</p><!-- /wp:html -->"
    posts = {name: create(title=name, slug=name, status="publish", content=around.format(text)) for name, (text, _part) in SHOWN.items()}
    pages = {name: page(f"reads-{name}", post) for name, post in posts.items()}
    get("/", "seed", posts["video"])
    for name, (_text, part) in SHOWN.items():
        own = content(get(f"/item/{name}/"))
        require(own is not None and part in own, f"the own page of {name} does not show {part}: {own!r}")
        same(content(get(f"/reads-{name}/")), own, f"the block that shows {name}")

    # A contributor's script is taken out when WordPress stores it, so neither page has it.
    attempt = around.format('<!-- wp:html --><img src="/x.png" onerror="alert(3)"><script>alert(3)</script><!-- /wp:html -->')
    status, made = rest(base_url, "POST", f"/wp/v2/{ITEM}", users["writer"], {"title": "attempt", "slug": "attempt", "content": attempt})
    same(status, 201, "a contributor's recipe")
    same(rest(base_url, "POST", f"/wp/v2/{ITEM}/{made['id']}", users["administrator"], {"status": "publish"})[0], 200, "publishing it")
    page("reads-attempt", made["id"])
    own = content(get("/item/attempt/"))
    require(own is not None and "alert(3)" in own and "<script" not in own and "onerror" not in own, f"a contributor's script: {own!r}")
    same(content(get("/reads-attempt/")), own, "the block that shows a contributor's recipe")

    # Nothing of a recipe that the visitor may not see; with its password, what its own page then shows.
    secret = around.format(f"<!-- wp:html -->{SVG}<!-- /wp:html -->")
    page("reads-secret", create(title="secret", slug="secret", status="publish", password=PASSWORD, content=secret))
    page("reads-private", create(title="own", slug="own", status="private", content=secret))
    for name in ("secret", "private"):
        html = get(f"/reads-{name}/")
        require("<section" in html and content(html) is None and SVG not in html, f"a visitor sees the content of the {name} recipe")
    own = content(get("/item/secret/", password=True))
    same((own, content(get("/reads-secret/", password=True))), (own, own), "the block after the password")
    require(own is not None and SVG in own, f"the own page after the password: {own!r}")

    # What is not, byte for byte, the content that WordPress rendered is filtered.
    page("reads-joined", posts["drawing"], "<script>alert(4)</script>")
    page("reads-kept", posts["drawing"], "option")
    section = lambda path, lane="": re.search('<section[^>]*title="[^"]*"[^>]*>(.*?)</section>', get(path, lane), re.DOTALL).group(1).strip()  # noqa: E731
    joined, kept = lambda: section("/reads-joined/"), lambda: section("/reads-kept/")
    rendered = lambda: rest(base_url, "GET", f"/wp/v2/pages/{pages['drawing']}", None)[1]["content"]["rendered"]  # noqa: E731
    preview = lambda: rest(  # noqa: E731
        base_url, "GET", f"/wp/v2/block-renderer/recipe-box/reader?context=edit&attributes[post]={posts['drawing']}", users["editor"]
    )[1]["rendered"]
    hidden = lambda: section("/reads-drawing/", "no-page")  # noqa: E731
    same(kept(), "<p>kept</p>alert(2)", "a text from an option")
    for name, use in (("a joined text", joined), ("core's REST answer", rendered), ("the editor's preview", preview), ("a recipe without a page", hidden)):
        html = use()
        require("FIRST" in html and "<svg" not in html and "<script" not in html, f"{name} is not filtered: {html!r}")

    # Each of these checks, taken out of the compiled plugin.
    bridge = "PrivateBridge.php"
    proof = r"\\wphx_internal\\[a-z0-9_\\]+\\PhpRenderedContent::isOwnPage\( \$html \)"
    checks = (
        ("the proof, for a joined text", bridge, proof, joined, "<script>alert(4)</script>"),
        ("the proof, for an option", bridge, proof, kept, "<script>alert(2)</script>"),
        ("the filter in REST", bridge, r"! \\wp_is_serving_rest_request\(\)", rendered, SVG),
        ("the filter in the preview", bridge, r"! \\wp_is_serving_rest_request\(\)", preview, SVG),
        ("the page of its own", "PhpRenderedContent.php", r"\\is_post_type_viewable\(\$postType\)", hidden, SVG),
    )
    for name, file, pattern, use, part in checks:
        html = without(site, plugin, scratch, file, pattern, "true", 1, use)
        require(part in html, f"without {name}, the page still shows {html!r}")
    links = check_links(site, plugin, scratch, users, base_url, rest, posts["drawing"])
    return [*SHOWN, "attempt", "secret", "private", *(name for name, *_ in checks), *links]


# What the author of a block writes as its link, and the `href` that a page then has. WordPress writes `&` in a link as
# `&#038;` and a space as `%20`. The rule for links keeps http, https, mailto, tel and sms, a path or a query of this site
# and a fragment, without the white space around them, and nothing that a browser or esc_url turns into something else.
LINKS = (
    ("https://example.org/a?b=1&c=2", "https://example.org/a?b=1&#038;c=2"),
    ("/jam/", "/jam/"),
    ("#jam", "#jam"),
    ("//other.test/x", ""),
    ("?paged=2", "?paged=2"),
    ("#jam:hot", ""),
    ("#jam%3Ahot", "#jam%3Ahot"),
    ("#jam/?at=10:30", "#jam/?at=10:30"),
    ("?at=10:30", ""),
    ("index.php?at=10:30", ""),
    ("index.php?p=3", "index.php?p=3"),
    (" \n/jam/\n", "/jam/"),
    ("/my jam.pdf", "/my%20jam.pdf"),
    ("mailto:cook@example.org?subject=Jam today", "mailto:cook@example.org?subject=Jam%20today"),
    ("tel:+1-555-0100", "tel:+1-555-0100"),
    ("sms:+15550100", "sms:+15550100"),
    ("\n//other.test/x", ""),
    ("/&#47;other.test/x", ""),
    ("/\\other.test/x", ""),
    ('/"/other.test/x', ""),
    ('/" onmouseover="alert(5)', ""),
    ("/\n/other.test/x", ""),
    ("javascript:alert(5)", ""),
    ("data:text/html,<script>alert(5)</script>", ""),
    ("jam", ""),
    ("", ""),
)
# The report of a refused link, after the name of the plugin. It does not hold the link.
REFUSED_LINK = (
    "the loader gave a text that is not an allowed link for the field link of block recipe-box/links; the link is empty. An allowed link "
    "starts with https://, http://, mailto:, tel:, sms:, one /, ? or #, or is a PHP file such as index.php, and has no line break or double "
    "quote in it."
)


def image(href: str) -> str:
    """The `src` that markup writes for the URL of an `href`: a browser cannot load a mail, phone or message link."""
    return "" if href.startswith(("mailto:", "tel:", "sms:")) else href


def check_links(site, plugin: Path, scratch: Path, users, base_url: str, rest, post: int) -> list[str]:
    """The block whose loader gives links to its markup, on a page of the site for each of LINKS."""

    def same(got: object, wanted: object, what: str) -> None:
        require(got == wanted, f"{what}: {got!r}, not {wanted!r}")

    def shown(number: int, lane: str = "") -> tuple[list[tuple[str, str, str]], list[str]]:
        """The href, the text and the src of each item of the block, and what the page reported about its links."""
        request = urllib.request.Request(f"{base_url}/links-{number}/", headers={"Host": "wordpresshx.test", "X-Lane": lane})
        with urllib.request.urlopen(request, timeout=30) as response:
            html = response.read().decode()
        block = re.search('<ul[^>]*wp-block-recipe-box-links[^>]*>(.*?)</ul>', html, re.DOTALL)
        require(block is not None, f"the page of link {number} has no block")
        require("onmouseover" not in block.group(1), f"the link {number} adds an attribute: {block.group(1)!r}")
        items = re.findall(r'<li><a href="([^"]*)">([^<]*)</a><img(?: [a-z]+="[^"]*")*? src="([^"]*)"[^>]*></li>', block.group(1))
        reports = re.search("<!--link reports (.*?)-->", html)
        require(reports is not None, f"the page of link {number} has no footer")
        return items, [report.split("): ", 1)[1] for report in json.loads(reports.group(1))]

    for number, (link, _wanted) in enumerate(LINKS):
        # As the block editor stores an attribute.
        block = json.dumps({"post": post, "source": link})
        for character in '<>&':
            block = block.replace(character, f"\\u{ord(character):04x}")
        block = block.replace('\\"', "\\u0022")
        body = {"slug": f"links-{number}", "title": f"links {number}", "status": "publish", "content": f"<!-- wp:recipe-box/links {block} /-->"}
        same(rest(base_url, "POST", "/wp/v2/pages", users["administrator"], body)[0], 201, f"creating the page for {link!r}")
    own = "http://wordpresshx.test/item/drawing/"
    for number, (link, wanted) in enumerate(LINKS):
        # An author who wrote no link made no mistake.
        reports = [REFUSED_LINK] if link != "" and wanted == "" else []
        same(shown(number), ([(own, "drawing", own), (wanted, "Source", image(wanted))], reports), f"the block with the link {link!r}")
    # The recipe's own link comes from a filter that any plugin may use.
    moved = [("", "drawing", ""), ("/jam/", "Source", "/jam/")]
    same(shown(1, "moves-links"), (moved, [REFUSED_LINK]), "the block while a plugin changes the links")
    # Two refused links of one field are one report.
    same(shown(3, "moves-links"), ([("", "drawing", ""), ("", "Source", "")], [REFUSED_LINK]), "the block with two refused links")

    # Without the check in the generated adapter, esc_url lets both through: links to another host.
    rule = r"\\preg_replace\( '~(?:[^'\\]|\\.)*', '', \$url \) \?\? ''"
    other = "//other.test/x"
    got = without(site, plugin, scratch, "PrivateBridge.php", rule, "$url", 1, lambda: shown(3, "moves-links"))
    same(got, ([(other, "drawing", other), (other, "Source", other)], []), "without the check of links")
    return [link for link, _wanted in LINKS]


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *_arguments):
        return None
