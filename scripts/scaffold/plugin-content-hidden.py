"""A post type that is hidden from visitors, in WordPress 7.0; a part of test-plugin-content.py.

A fourth Haxe-only plugin, on the same site, keeps the messages that visitors send in a post type with
`hiddenFromVisitors: true`, with a taxonomy of its own, and has a block that shows one. A visitor, a subscriber, a
contributor, an author, an editor and an administrator each ask for published messages, two of a visitor's text and one that
the author sent, and for a pending one of the author. Every expected answer is written by hand:

- no URL of the site shows them: not the message's page, an archive, a search, a feed, a sitemap or a query for the type;
- the REST API has neither the messages nor the type;
- the same addresses do show a bulletin, a post of a public type of the same plugin with a taxonomy and an archive, or a post
  of WordPress, so each one is an address where a post can appear;
- in wp-admin only the editor and the administrator get the list, the edit screens and the menu entry, and the author opens
  no edit screen of their own message;
- the plugin's own `Posts.find`, `Posts.list` and `Posts.listWithTotal` give each message only to its author and to who may
  edit it, with a total and a page of those alone, and `Posts.trash` refuses an author their own message;
- only the editor and the administrator look up a term of the taxonomy;
- a `<script>` that a visitor's message brought in, stored by a request of an administrator, does not reach the block's page.

The plugin also has a post type class `Notice`, as the plugin of plugin-content-fields.py on the same site does, whose posts
are at `/notice/`. This one chooses `/front-desk-notices/` with `urlSlug`, and both plugins show their notices. A copy of the
plugin with another slug shows what an update that changes it does before the rewrite rules are flushed.

Copies of the plugin without `public`, without `show_in_rest`, without one of the capabilities, and with the rule of
`Posts.find` for other post types, show that each of these checks can fail.
"""

from __future__ import annotations

import re
from pathlib import Path

SLUG = "front-desk"
MESSAGE = "front_desk_message"
REASON = "front_desk_reason"
BULLETIN = "front_desk_bulletin"
SUBJECT = "front_desk_subject"
NOTICE = "front_desk_notice"
# The type of the class `Notice` in plugin-content-fields.py.
OTHER_NOTICE = "notice_board_notice"

SITE = """package front.desk;

import front.desk.editor.InboxEditor;
import front.desk.markup.InboxView;
import wordpresshx.WordPress;

/** Messages that visitors send to the front desk. */
final class Site {
	public static final definition = WordPress.plugin({
		postTypes: [
			PostTypes.of(Message, {hiddenFromVisitors: true, menuIcon: "email"}),
			PostTypes.of(Bulletin, {hasArchive: true}),
			PostTypes.of(Notice, {urlSlug: "front-desk-notices", hasArchive: true})
		],
		taxonomies: [
			Taxonomies.of(Reason, {postTypes: [Message], hierarchical: true}),
			Taxonomies.of(Subject, {urlSlug: "front-desk-subjects", postTypes: [Bulletin], hierarchical: true})
		],
		blocks: [
			Blocks.dynamicBlock(Inbox, {
				title: "Inbox",
				category: Widgets,
				edit: InboxEditor.edit,
				load: Messages.latest,
				render: InboxView.render
			})
		],
		routes: [
			Rest.post("/messages", Public, Messages.send),
			Rest.get("/messages", Public, Messages.all),
			Rest.get("/messages/{id}", Public, Messages.read),
			Rest.post("/messages/{id}/hold", UserCan(ManageOptions), Messages.hold),
			Rest.post("/messages/{id}/trash", Public, Messages.trash)
		]
	});
}
"""

MESSAGE_SOURCE = """package front.desk;

/** What a visitor sent, the post type `front_desk_message`. */
@:structInit final class Message {
	public final sender = "";
}
"""

REASON_SOURCE = """package front.desk;

/** Why a visitor wrote, the taxonomy `front_desk_reason`. */
@:structInit final class Reason {}
"""

BULLETIN_SOURCE = """package front.desk;

/** What the front desk tells everybody, the post type `front_desk_bulletin`. */
@:structInit final class Bulletin {}
"""

NOTICE_SOURCE = """package front.desk;

/** A notice, the post type `front_desk_notice`; another plugin of the site has a class of this name too. */
@:structInit final class Notice {}
"""

SUBJECT_SOURCE = """package front.desk;

/** What a bulletin is about, the taxonomy `front_desk_subject`. */
@:structInit final class Subject {}
"""

INBOX_SOURCE = """package front.desk;

/** A block that shows the last published message by title, of those that the user may read. */
@:structInit final class Inbox {
	public final heading = "";
}
"""

SHOWN_SOURCE = """package front.desk;

import wordpresshx.api.RenderedContent;

/** One message as the block shows it. */
typedef Shown = {
	final title:String;
	final content:RenderedContent;
}
"""

MESSAGES_SOURCE = """package front.desk;

import wordpresshx.api.Posts;

typedef Sent = {
	final title:String;
	final text:String;
}

typedef Listed = {
	final first:Array<String>;
	final total:Int;
	final withHeld:Array<String>;
}

final class Messages {
	/** Any visitor may send a message, so nobody is asked for a right. */
	public static function send(body:Sent):{final id:Int;} {
		return switch Posts.createWithoutPermissionCheck(Message, {
			title: body.title,
			content: body.text,
			status: Publish,
			terms: {taxonomy: Reason, slugs: ["refund-request"]},
			meta: {sender: "Ann"}
		}) {
			case Created(message): {id: message.id};
			case Refused(_) | Failed(_): {id: 0};
		};
	}

	public static function read(id:Int):{final title:String; final sender:String;} {
		final message = Posts.find(Message, id);
		return message == null ? {title: "none", sender: ""} : {title: message.title, sender: message.meta.sender};
	}

	/** A page of one published message with the total of all, and the messages of two statuses. */
	public static function all():Listed {
		final page = Posts.listWithTotal(Message, {orderBy: Title, order: Asc, perPage: 1});
		final withHeld = Posts.list(Message, {orderBy: Title, order: Asc, status: [Publish, Pending]});
		return {first: [for (message in page.posts) message.title], total: page.total, withHeld: [for (message in withHeld) message.title]};
	}

	/** An administrator puts a message aside. */
	public static function hold(id:Int):{final answer:String;} {
		final message = Posts.find(Message, id);
		if (message == null) {
			return {answer: "none"};
		}
		return switch Posts.update(message, {status: Pending}) {
			case Updated(_): {answer: "held"};
			case Refused(_): {answer: "refused"};
			case Failed(_): {answer: "failed"};
		};
	}

	public static function trash(id:Int):{final answer:String;} {
		final message = Posts.find(Message, id);
		if (message == null) {
			return {answer: "none"};
		}
		return switch Posts.trash(message) {
			case Removed: {answer: "removed"};
			case Refused(_): {answer: "refused"};
			case Failed: {answer: "failed"};
		};
	}

	public static function latest(block:Inbox):Shown {
		final messages = Posts.list(Message, {perPage: 1, orderBy: Title});
		return messages.length == 0 ? {title: block.heading, content: Posts.noContent()} : {
			title: messages[0].title,
			content: Posts.renderedContent(messages[0]) ?? Posts.noContent()
		};
	}
}
"""

EDITOR_SOURCE = """package front.desk.editor;

final class InboxEditor {
	public static function edit(props:EditProps<Inbox>):BrowserNode {
		return <div {...BlockProps.edit({})}>{props.attributes.heading}</div>;
	}
}
"""

VIEW_SOURCE = """package front.desk.markup;

import front.desk.Inbox;
import front.desk.Shown;
import wordpress.hx.hxx.ServerMarkup;

final class InboxView {
	public static function render(block:Inbox, message:Shown):ServerMarkup {
		return <section title={message.title}>{message.content}</section>;
	}
}
"""

SOURCES = {
    "Site.hx": SITE,
    "Message.hx": MESSAGE_SOURCE,
    "Reason.hx": REASON_SOURCE,
    "Bulletin.hx": BULLETIN_SOURCE,
    "Notice.hx": NOTICE_SOURCE,
    "Subject.hx": SUBJECT_SOURCE,
    "Inbox.hx": INBOX_SOURCE,
    "Shown.hx": SHOWN_SOURCE,
    "Messages.hx": MESSAGES_SOURCE,
    "editor/InboxEditor.hx": EDITOR_SOURCE,
    "markup/InboxView.hx": VIEW_SOURCE,
}

# The lane installs its site with search engines discouraged, and WordPress then has no sitemaps.
# The checks replace files of the plugin: PHP reads them again at once, not after the two seconds of OPcache.
MU_PLUGIN = """<?php
if ( str_contains( $_SERVER['REQUEST_URI'] ?? '', 'sitemap' ) ) {
	add_filter( 'pre_option_blog_public', static fn() => '1' );
}
if ( function_exists( 'opcache_invalidate' ) && is_dir( WP_PLUGIN_DIR . '/front-desk' ) ) {
	foreach ( new RecursiveIteratorIterator( new RecursiveDirectoryIterator( WP_PLUGIN_DIR . '/front-desk' ) ) as $file ) {
		in_array( $file->getFilename(), array( 'PrivateBridge.php', 'PhpTypedReads.php' ), true ) && opcache_invalidate( $file->getPathname(), true );
	}
}
"""

TITLE = "Zebra question"
SCRIPT = '<script>alert("visitor")</script>'
TEXT = "<p>May I bring quokkas?</p>" + SCRIPT
# The search for `quokka` prints that word itself.
MARKS = (TITLE, "bring quokkas")
# A visitor's, and two of the author: a published one and one that an administrator put aside.
VISITOR_TITLE = "Emu question"
OWN_TITLE = "Yak question"
HELD_TITLE = "Ibis question"
TITLES = (VISITOR_TITLE, HELD_TITLE, OWN_TITLE, TITLE)
TERM = "Refund request"
# What everybody may read.
BULLETIN_TITLE = "Wombat bulletin"
POST_TITLE = "Numbat post"
SUBJECT_TERM = "Office hours"
PUBLIC_TEXT = "<p>All quokkas are asleep.</p>"

ROLES = ("visitor", "subscriber", "writer", "author", "editor", "administrator")
# Who manages the messages in wp-admin; `writer` is a contributor.
MANAGERS = ("editor", "administrator")
PASSWORD = "hidden-lane-only-7"


def require(condition: bool, message: str) -> None:
    if not condition:
        raise SystemExit(message)


def check(site, plugin: Path, scratch: Path, users: dict[str, dict[str, object]], rest, new_browser, admin_login, without) -> dict[str, object]:
    """Every check above; `new_browser` gives a browser without cookies, and `without` is that of plugin-content-reads.py."""
    base_url = f"http://127.0.0.1:{site.port()}"
    admin = users["administrator"]

    def same(got: object, wanted: object, what: str) -> None:
        require(got == wanted, f"{what}: {got!r}, not {wanted!r}")

    def asked(method: str, path: str, user: dict[str, object] | None, body: object, wanted: int) -> dict[str, object]:
        status, answer = rest(base_url, method, path, user, body)
        require(status == wanted, f"{method} {path} answered {status}: {answer!r}")
        return answer

    # An author, and a password to log in with for each user but the administrator, who has one.
    author = {"username": "wordpresshx_author", "email": "wordpresshx_author@example.invalid", "roles": ["author"], "password": PASSWORD}
    author_id = asked("POST", "/wp/v2/users", admin, author, 201)["id"]
    application = asked("POST", f"/wp/v2/users/{author_id}/application-passwords", admin, {"name": "wordpresshx-content-lane"}, 201)
    people: dict[str, dict[str, object] | None] = {
        "visitor": None,
        "author": {"id": author_id, "login": "wordpresshx_author", "password": application["password"]},
        **{name: users[name] for name in ("subscriber", "writer", "editor", "administrator")},
    }
    browsers = {name: new_browser() for name in ROLES}
    for name in ("subscriber", "writer", "editor"):
        asked("POST", f"/wp/v2/users/{users[name]['id']}", admin, {"password": PASSWORD}, 200)
    for name in ROLES[1:]:
        browsers[name].log_in(admin_login if name == "administrator" else (people[name]["login"], PASSWORD))

    # A term of the taxonomy, which the administrator adds on its screen.
    _status, _location, html = browsers["administrator"].request("GET", f"/wp-admin/edit-tags.php?taxonomy={REASON}&post_type={MESSAGE}")
    nonce = re.search(r'name="_wpnonce_add-tag" value="([0-9a-f]+)"', html)
    require(nonce is not None, "the screen of the taxonomy has no form for a term")
    form = {"action": "add-tag", "taxonomy": REASON, "post_type": MESSAGE, "tag-name": TERM, "_wpnonce_add-tag": nonce[1]}
    status, _location, _html = browsers["administrator"].request("POST", "/wp-admin/edit-tags.php", list(form.items()))
    same(status, 302, "adding a term")

    # The administrator's request stores the visitor's text as it is, with its script.
    send = f"/{SLUG}/v1/messages"
    ids: dict[str, int] = {}
    for title, sender, text in ((TITLE, "administrator", TEXT), (VISITOR_TITLE, "visitor", ""), (OWN_TITLE, "author", ""), (HELD_TITLE, "author", "")):
        ids[title] = asked("POST", send, people[sender], {"title": title, "text": text}, 200)["id"]
        require(ids[title] > 0, f"the message {title} was not stored")
    published, own, held = ids[TITLE], ids[OWN_TITLE], ids[HELD_TITLE]
    same(asked("POST", f"{send}/{held}/hold", admin, {}, 200), {"answer": "held"}, "putting a message aside")
    inbox = {"slug": "inbox", "title": "Inbox", "status": "publish", "content": "<!-- wp:front-desk/inbox /-->"}
    asked("POST", "/wp/v2/pages", admin, inbox, 201)

    subject = asked("POST", f"/wp/v2/{SUBJECT}", admin, {"name": SUBJECT_TERM}, 201)["id"]
    shown = {"title": BULLETIN_TITLE, "content": PUBLIC_TEXT, SUBJECT: [subject]}
    bulletin = asked("POST", f"/wp/v2/{BULLETIN}", admin, {**shown, "status": "publish"}, 201)["id"]
    waiting = asked("POST", f"/wp/v2/{BULLETIN}", admin, {**shown, "status": "pending"}, 201)["id"]
    post = asked("POST", "/wp/v2/posts", admin, {"title": POST_TITLE, "content": PUBLIC_TEXT, "status": "publish"}, 201)["id"]

    def visit(name: str, path: str) -> tuple[int, str]:
        """The answer that a browser ends at: WordPress sends some addresses on to a shorter one."""
        status, location, html = browsers[name].request("GET", path)
        if status == 301:
            status, _location, html = browsers[name].request("GET", location.removeprefix("http://wordpresshx.test"))
        return status, html

    # The site's pages: the address of a message, its status, and the same address of the bulletin, or of a post of WordPress
    # where the site shows no other type, with a text that it shows. WordPress leaves a query for a type without pages out,
    # and shows the home page.
    pages = (
        ("/message/zebra-question/", 404, "/bulletin/wombat-bulletin/", BULLETIN_TITLE),
        ("/message/", 404, "/bulletin/", BULLETIN_TITLE),
        # WordPress answers every such address with a feed, also one of a name that nothing has.
        ("/message/feed/", 200, "/bulletin/feed/", BULLETIN_TITLE),
        ("/reason/refund-request/", 404, "/front-desk-subjects/office-hours/", BULLETIN_TITLE),
        (f"/?p={published}", 404, f"/?p={bulletin}", BULLETIN_TITLE),
        (f"/?p={published}&post_type={MESSAGE}", 404, f"/?p={bulletin}&post_type={BULLETIN}", BULLETIN_TITLE),
        (f"/?p={own}&post_type={MESSAGE}", 404, f"/?p={bulletin}&post_type={BULLETIN}", BULLETIN_TITLE),
        (f"/?p={held}&post_type={MESSAGE}&preview=true", 404, f"/?p={waiting}&post_type={BULLETIN}&preview=true", BULLETIN_TITLE),
        (f"/?post_type={MESSAGE}", 200, f"/?post_type={BULLETIN}", BULLETIN_TITLE),
        (f"/?{MESSAGE}=zebra-question", 200, f"/?{BULLETIN}=wombat-bulletin", BULLETIN_TITLE),
        (f"/?{REASON}=refund-request", 200, f"/?{SUBJECT}=office-hours", BULLETIN_TITLE),
        ("/?s=quokka", 200, "/?s=quokka", BULLETIN_TITLE),
        (f"/?s=quokka&post_type={MESSAGE}", 200, f"/?s=quokka&post_type={BULLETIN}", BULLETIN_TITLE),
        ("/feed/", 200, "/feed/", POST_TITLE),
        ("/?s=quokka&feed=rss2", 200, "/?s=quokka&feed=rss2", BULLETIN_TITLE),
        (f"/feed/?post_type={MESSAGE}", 200, f"/feed/?post_type={BULLETIN}", BULLETIN_TITLE),
        (f"/wp-sitemap-posts-{MESSAGE}-1.xml", 404, f"/wp-sitemap-posts-{BULLETIN}-1.xml", "/bulletin/wombat-bulletin/"),
        (f"/wp-sitemap-taxonomies-{REASON}-1.xml", 404, f"/wp-sitemap-taxonomies-{SUBJECT}-1.xml", "/front-desk-subjects/office-hours/"),
    )
    for path, wanted, partner, text in pages:
        # Only who may edit the bulletin that waits sees its preview.
        status, html = visit("administrator" if "preview" in partner else "visitor", partner)
        require(status == 200 and text in html, f"{partner} answered {status} without {text!r}, so {path} proves nothing")
        for name in ROLES:
            status, html = visit(name, path)
            same(status, wanted, f"{path} for {name}")
            for mark in (*TITLES, MARKS[1], TERM):
                require(mark not in html, f"{path} shows {name} a message: {mark!r}")
    status, _location, index = browsers["visitor"].request("GET", "/wp-sitemap.xml")
    require(status == 200 and BULLETIN in index and SUBJECT in index, f"the sitemap has no bulletins: {status} {index}")
    require(MESSAGE not in index and REASON not in index, f"the sitemap has the messages: {index}")

    # Two plugins with a post type class `Notice`, each with a notice at its own address.
    for post_type, path, title in ((OTHER_NOTICE, "/notice/board-koala/", "Board koala"), (NOTICE, "/front-desk-notices/desk-koala/", "Desk koala")):
        link = asked("POST", f"/wp/v2/{post_type}", admin, {"title": title, "status": "publish"}, 201)["link"]
        same(link, f"http://wordpresshx.test{path}", f"the link of {title}")
        status, html = visit("visitor", path)
        require(status == 200 and title in html, f"{path} answered {status} without {title!r}")
    status, html = visit("visitor", "/front-desk-notices/")
    require(status == 200 and "Desk koala" in html, f"the archive of the front desk's notices answered {status} without its notice")

    # The REST API.
    for name in ROLES:
        user = people[name]
        for path, partner in (
            (f"/wp/v2/{MESSAGE}", f"/wp/v2/{BULLETIN}"),
            (f"/wp/v2/{MESSAGE}/{published}", f"/wp/v2/{BULLETIN}/{bulletin}"),
            (f"/wp/v2/{REASON}", f"/wp/v2/{SUBJECT}"),
        ):
            same(asked("GET", path, user, None, 404)["code"], "rest_no_route", f"{path} for {name}")
            asked("GET", partner, user, None, 200)
        refused = 401 if user is None else 403
        same(asked("GET", f"/wp/v2/types/{MESSAGE}", user, None, refused)["code"], "rest_cannot_read_type", f"the type for {name}")
        same(asked("GET", f"/wp/v2/types/{BULLETIN}", user, None, 200)["slug"], BULLETIN, f"the type of the bulletins for {name}")
        found = {item["id"] for item in asked("GET", "/wp/v2/search?search=quokka", user, None, 200)}
        same(found, {bulletin, post}, f"the REST search for {name}")
        for path, hidden, public in (("types", MESSAGE, BULLETIN), ("taxonomies", REASON, SUBJECT)):
            names = asked("GET", f"/wp/v2/{path}", user, None, 200)
            same((hidden in names, public in names), (False, True), f"the {path} for {name}")

        # The plugin's own code: a message is for its author and for who may edit it, whatever its status.
        readable = TITLES if name in MANAGERS else (HELD_TITLE, OWN_TITLE) if name == "author" else ()
        for title, message in ids.items():
            wanted = {"title": title, "sender": "Ann"} if title in readable else {"title": "none", "sender": ""}
            same(asked("GET", f"{send}/{message}", user, None, 200), wanted, f"the message {title} for {name}")
        # The first page has one message of those that the user may read, and the total counts no other one.
        public = [title for title in readable if title != HELD_TITLE]
        listed = {"first": public[:1], "total": len(public), "withHeld": list(readable)}
        same(asked("GET", send, user, None, 200), listed, f"the lists of messages for {name}")

    # wp-admin. The author does not get the messages that they sent either.
    entry = f"edit.php?post_type={MESSAGE}"

    def screens(name: str) -> dict[str, tuple[int, bool]]:
        """The status of each screen, and whether it shows what the screen is for."""
        wanted = {
            entry: TITLE,
            f"post-new.php?post_type={MESSAGE}": 'name="post_title"',
            f"post.php?post={published}&action=edit": f'value="{TITLE}"',
            f"post.php?post={own}&action=edit": f'value="{OWN_TITLE}"',
            f"post.php?post={held}&action=edit": f'value="{HELD_TITLE}"',
            f"edit-tags.php?taxonomy={REASON}&post_type={MESSAGE}": 'name="tag-name"',
        }
        answers = {path: browsers[name].request("GET", "/wp-admin/" + path) for path in wanted}
        return {path: (answers[path][0], text in answers[path][2]) for path, text in wanted.items()}

    for name in ROLES:
        for path, (status, shown_there) in screens(name).items():
            if name in MANAGERS:
                same((status, shown_there), (200, True), f"{path} for {name}")
            else:
                require(status != 200 and not shown_there, f"{path} answered {name} with {status}")
        if name != "visitor":
            status, _location, html = browsers[name].request("GET", "/wp-admin/profile.php")
            same((status, entry in html), (200, name in MANAGERS), f"the menu entry for {name}")
        if name in ("writer", "author"):
            status, _location, listed = browsers[name].request("GET", f"/wp-admin/edit.php?post_type={BULLETIN}")
            menu = f"edit.php?post_type={BULLETIN}" in html
            same((status, BULLETIN_TITLE in listed, menu), (200, True, True), f"the list and the menu entry of the bulletins for {name}")

    def trashed(message: int) -> str:
        return asked("POST", f"{send}/{message}/trash", people["author"], {}, 200)["answer"]

    same((trashed(own), trashed(held)), ("refused", "refused"), "the author's own messages, put in the trash")

    # The look-up of the box for terms in wp-admin.
    def looked_up(name: str) -> str:
        return browsers[name].request("GET", f"/wp-admin/admin-ajax.php?action=ajax-tag-search&tax={REASON}&q=refund")[2].strip()

    for name in ROLES[1:]:
        same(looked_up(name), TERM if name in MANAGERS else "-1", f"looking up a term as {name}")

    # The block shows the message without its script, and only to who may read it.
    def inbox_page(name: str) -> tuple[int, bool, bool]:
        status, _location, html = browsers[name].request("GET", "/inbox/")
        return status, MARKS[1] in html, SCRIPT in html

    same(inbox_page("editor"), (200, True, False), "the block's page for an editor: its status, the text and the script")
    same(inbox_page("visitor"), (200, False, False), "the block's page for a visitor")

    # Each check can fail. A post type that is public shows its page, and the block prints the script of the stored text.
    def bridge(pattern: str, weaker: str, times: int, use):
        return without(site, plugin, scratch, "PrivateBridge.php", pattern, weaker, times, use)

    def query_page() -> tuple[int, bool]:
        status, html = visit("visitor", f"/?p={published}&post_type={MESSAGE}")
        return status, MARKS[1] in html

    # The type and its taxonomy.
    shown = bridge(r"'public'\s+=> false", "'public' => true", 2, lambda: (query_page(), inbox_page("editor")))
    same(shown, ((200, True), (200, True, True)), "the message's page and the block's page of a public type")
    # The taxonomy, the type and its meta value.
    path = f"/wp/v2/{MESSAGE}/{published}"
    status, answer = bridge(r"'show_in_rest'\s+=> false", "'show_in_rest' => true", 3, lambda: rest(base_url, "GET", path, None))
    same((status, answer.get("title")), (200, {"rendered": TITLE}), "the message for a visitor, of a type in the REST API")
    def capability(name: str, use):
        """What `use` gives with the capability `name` of posts in place of that to edit or delete the posts of others."""
        return bridge(rf"'{name}'\s+=> '(?:edit|delete)_others_posts'", f"'{name}' => '{name}'", 1, use)

    same(capability("edit_posts", lambda: screens("writer")[entry]), (200, True), "the list for a contributor, of a type without `edit_posts`")
    opened = capability("edit_published_posts", lambda: screens("author")[f"post.php?post={own}&action=edit"])
    same(opened, (200, True), "the author's own message, of a type without `edit_published_posts`")
    same(capability("delete_published_posts", lambda: trashed(own)), "removed", "the author's published message, without `delete_published_posts`")
    same(capability("delete_posts", lambda: trashed(held)), "removed", "the author's pending message, without `delete_posts`")
    terms = bridge(r"'assign_terms'\s+=> 'edit_others_posts'", "'assign_terms' => 'edit_posts'", 1, lambda: looked_up("writer"))
    same(terms, TERM, "looking up a term as a contributor, of a taxonomy with the capability of posts")
    # An update that changes the address, before anybody flushes the rewrite rules: the new address is not in them yet, and
    # the old one still is. The slug is of this notice only: WordPress sends a 404 on to any post with the slug that it asks for.
    moved = bridge("'front-desk-notices'", "'front-desk-news'", 1, lambda: [
        visit("visitor", f"/{slug}/desk-koala/")[0] for slug in ("front-desk-news", "front-desk-notices")
    ])  # fmt: skip
    same(moved, [404, 200], "the new and the old address after an update without a flush")
    # Posts.find with the rule for other post types: every published post is for everybody.
    shown = without(
        site, plugin, scratch, "PhpTypedReads.php", MESSAGE, "front_desk_other", 4,
        lambda: asked("GET", f"{send}/{published}", None, None, 200)["title"],
    )  # fmt: skip
    same(shown, TITLE, "the message for a visitor, of a plugin that reads it as any other post")
    return {"roles": list(ROLES), "pages": len(pages), "managers": list(MANAGERS), "without": ["public", "show_in_rest", "capabilities", "assign_terms", "reads"]}
