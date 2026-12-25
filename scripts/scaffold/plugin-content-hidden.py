"""A post type that is hidden from visitors, in WordPress 7.0; a part of test-plugin-content.py.

A fourth Haxe-only plugin, on the same site, keeps the messages that visitors send in a post type with
`hiddenFromVisitors: true`, with a taxonomy of its own, and has a block that shows them. A visitor, a subscriber, a
contributor, an author, an editor and an administrator each ask for a published message and for a pending one that the author
sent. Every expected answer is written by hand:

- no URL of the site shows them: not the message's page, an archive, a search, a feed, a sitemap or a query for the type;
- the REST API has neither the messages nor the type;
- in wp-admin only the editor and the administrator get the list, the edit screens and the menu entry;
- the plugin's own `Posts.find` gives the published one to everybody, and the pending one to who sent it and who may edit it;
- a `<script>` that a visitor's message brought in, stored by a request of an administrator, does not reach the block's page.

Copies of the plugin without `public`, `show_in_rest` or the capabilities show that each of these checks can fail.
"""

from __future__ import annotations

from pathlib import Path

SLUG = "front-desk"
MESSAGE = "front_desk_message"
REASON = "front_desk_reason"

SITE = """package front.desk;

import front.desk.editor.InboxEditor;
import front.desk.markup.InboxView;
import wordpresshx.WordPress;

/** Messages that visitors send to the front desk. */
final class Site {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Message, {hiddenFromVisitors: true, menuIcon: "email"})],
		taxonomies: [Taxonomies.of(Reason, {postTypes: [Message], hierarchical: true})],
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
			Rest.get("/messages/{id}", Public, Messages.read)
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

INBOX_SOURCE = """package front.desk;

/** A block that shows the latest published message. */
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

import wordpresshx.api.PostStatus;
import wordpresshx.api.Posts;

typedef Sent = {
	final title:String;
	final text:String;
	final published:Bool;
}

final class Messages {
	/** Any visitor may send a message, so nobody is asked for a right. */
	public static function send(body:Sent):{final id:Int;} {
		final status:PostStatus = body.published ? Publish : Pending;
		return switch Posts.createWithoutPermissionCheck(Message, {
			title: body.title,
			content: body.text,
			status: status,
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

	public static function latest(block:Inbox):Shown {
		final messages = Posts.list(Message, {perPage: 1});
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
    "Inbox.hx": INBOX_SOURCE,
    "Shown.hx": SHOWN_SOURCE,
    "Messages.hx": MESSAGES_SOURCE,
    "editor/InboxEditor.hx": EDITOR_SOURCE,
    "markup/InboxView.hx": VIEW_SOURCE,
}

# The checks replace PrivateBridge.php: PHP reads it again at once, not after the two seconds of OPcache.
MU_PLUGIN = """<?php
function_exists( 'opcache_invalidate' ) && opcache_invalidate( WP_PLUGIN_DIR . '/front-desk/includes/PrivateBridge.php', true );
"""

TITLE = "Zebra question"
SCRIPT = '<script>alert("visitor")</script>'
TEXT = "<p>May I bring quokkas?</p>" + SCRIPT
# The search for `quokka` prints that word itself.
MARKS = (TITLE, "bring quokkas")
OWN_TITLE = "Yak question"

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

    # The administrator's request stores the visitor's text as it is, with its script.
    send = f"/{SLUG}/v1/messages"
    published = asked("POST", send, admin, {"title": TITLE, "text": TEXT, "published": True}, 200)["id"]
    pending = asked("POST", send, people["author"], {"title": OWN_TITLE, "text": "", "published": False}, 200)["id"]
    require(published > 0 and pending > 0, f"the messages were not stored: {published}, {pending}")
    inbox = {"slug": "inbox", "title": "Inbox", "status": "publish", "content": "<!-- wp:front-desk/inbox /-->"}
    asked("POST", "/wp/v2/pages", admin, inbox, 201)

    def visit(name: str, path: str) -> tuple[int, str]:
        """The answer that a browser ends at: WordPress sends some addresses on to a shorter one."""
        status, location, html = browsers[name].request("GET", path)
        if status == 301:
            status, _location, html = browsers[name].request("GET", location.removeprefix("http://wordpresshx.test"))
        return status, html

    # The site's pages. WordPress leaves a query for a type or a taxonomy without pages out, and shows the home page.
    pages = {
        "/message/zebra-question/": 404,
        "/message/": 404,
        # WordPress answers every such address with a feed, also one of a name that nothing has.
        "/message/feed/": 200,
        "/no-such-name/feed/": 200,
        f"/{MESSAGE}/zebra-question/": 404,
        "/reason/": 404,
        f"/?p={published}": 404,
        f"/?p={published}&post_type={MESSAGE}": 404,
        f"/?p={pending}&post_type={MESSAGE}&preview=true": 404,
        f"/?post_type={MESSAGE}": 200,
        "/?post_type=any": 200,
        f"/?{MESSAGE}=zebra-question": 200,
        "/?s=quokka": 200,
        f"/?s=quokka&post_type={MESSAGE}": 200,
        "/feed/": 200,
        "/?s=quokka&feed=rss2": 200,
        f"/feed/?post_type={MESSAGE}": 200,
        "/comments/feed/": 200,
        f"/wp-sitemap-posts-{MESSAGE}-1.xml": 404,
        f"/wp-sitemap-taxonomies-{REASON}-1.xml": 404,
    }
    for name in ROLES:
        for path, wanted in pages.items():
            status, html = visit(name, path)
            same(status, wanted, f"{path} for {name}")
            for mark in (*MARKS, OWN_TITLE):
                require(mark not in html, f"{path} shows {name} a message: {mark!r}")
    status, _location, index = browsers["visitor"].request("GET", "/wp-sitemap.xml")
    require(status == 200 and "wp-sitemap-posts-page-1.xml" in index and SLUG.replace("-", "_") not in index, f"the sitemap: {status} {index}")

    # The REST API.
    for name in ROLES:
        user = people[name]
        for path in (f"/wp/v2/{MESSAGE}", f"/wp/v2/{MESSAGE}/{published}", f"/wp/v2/{REASON}"):
            same(asked("GET", path, user, None, 404)["code"], "rest_no_route", f"{path} for {name}")
        same(asked("GET", f"/wp/v2/posts/{published}", user, None, 404)["code"], "rest_post_invalid_id", f"the message as a post for {name}")
        refused = 401 if user is None else 403
        same(asked("GET", f"/wp/v2/types/{MESSAGE}", user, None, refused)["code"], "rest_cannot_read_type", f"the type for {name}")
        same(asked("GET", "/wp/v2/search?search=quokka", user, None, 200), [], f"the REST search for {name}")
        require(MESSAGE not in asked("GET", "/wp/v2/types", user, None, 200), f"the types list the messages for {name}")
        require(REASON not in asked("GET", "/wp/v2/taxonomies", user, None, 200), f"the taxonomies list the reasons for {name}")

        # The plugin's own code: the rules of Posts.find, as for every type.
        same(asked("GET", f"{send}/{published}", user, None, 200), {"title": TITLE, "sender": "Ann"}, f"the published message for {name}")
        reads = name in ("author", *MANAGERS)
        shown = {"title": OWN_TITLE, "sender": "Ann"} if reads else {"title": "none", "sender": ""}
        same(asked("GET", f"{send}/{pending}", user, None, 200), shown, f"the author's pending message for {name}")

    # wp-admin. The author does not get the message that they sent either.
    entry = f"edit.php?post_type={MESSAGE}"

    def screens(name: str) -> dict[str, tuple[int, bool]]:
        """The status of each screen, and whether it shows what the screen is for."""
        wanted = {
            entry: TITLE,
            f"post-new.php?post_type={MESSAGE}": 'name="post_title"',
            f"post.php?post={published}&action=edit": f'value="{TITLE}"',
            f"post.php?post={pending}&action=edit": f'value="{OWN_TITLE}"',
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

    # The block shows the message without its script.
    def inbox_page() -> tuple[int, bool, bool]:
        status, _location, html = browsers["visitor"].request("GET", "/inbox/")
        return status, MARKS[1] in html, SCRIPT in html

    same(inbox_page(), (200, True, False), "the block's page: its status, the text and the script")

    # Each check can fail. A post type that is public shows its page, and the block prints the script of the stored text.
    def bridge(pattern: str, weaker: str, times: int, use):
        return without(site, plugin, scratch, "PrivateBridge.php", pattern, weaker, times, use)

    def query_page() -> tuple[int, bool]:
        status, html = visit("visitor", f"/?p={published}&post_type={MESSAGE}")
        return status, MARKS[1] in html

    # The type and its taxonomy.
    shown = bridge(r"'public'\s+=> false", "'public' => true", 2, lambda: (query_page(), inbox_page()))
    same(shown, ((200, True), (200, True, True)), "the message's page and the block's page of a public type")
    # The taxonomy, the type and its meta value.
    path = f"/wp/v2/{MESSAGE}/{published}"
    status, answer = bridge(r"'show_in_rest'\s+=> false", "'show_in_rest' => true", 3, lambda: rest(base_url, "GET", path, None))
    same((status, answer.get("title")), (200, {"rendered": TITLE}), "the message for a visitor, of a type in the REST API")
    listed = bridge(r"'edit_posts'\s+=> 'edit_others_posts'", "'edit_posts' => 'edit_posts'", 1, lambda: screens("writer")[entry])
    same(listed, (200, True), "the list for a contributor, of a type with the capabilities of posts")
    return {"roles": list(ROLES), "pages": len(pages), "managers": list(MANAGERS), "without": ["public", "show_in_rest", "capabilities"]}
