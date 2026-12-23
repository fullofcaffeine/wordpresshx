"""The fields of a post write that only some plugins need, in WordPress 7.0; a part of test-plugin-content.py.

A third Haxe-only plugin, on the same site, writes the excerpt, author, date, parent and featured image of a hierarchical
post type and WordPress's own categories and tags, and restores posts from the trash. Its routes ask nobody for a right, so
that only the write itself does. Every expected value is written by hand and read back through core's REST API:

- all fields at once, the status and both dates of a post on a site that is six hours behind UTC, and each field alone;
- the date of a published, a scheduled and an undated draft post, read and written back in three time zones;
- the writes of REFUSED, each with its reason, after which nothing in the database has changed; each of them goes through on
  a copy of the plugin without the check that stops it.
"""

from __future__ import annotations

import base64
import json
import re
import urllib.request
from pathlib import Path

SLUG = "notice-board"
NOTICE = "notice_board_notice"

SITE = """package notice.board;

import wordpresshx.WordPress;

/** Notices below notices, and news in the site's own categories. */
final class Site {
	public static final definition = WordPress.plugin({
		postTypes: [
			PostTypes.of(Notice, {hierarchical: true, supports: [Title, Author, Excerpt, Thumbnail]})
		],
		routes: [
			Rest.post("/notices/{id}", Public, Notices.save),
			Rest.post("/dates/{id}", Public, Dates.keep),
			Rest.post("/news/{id}", Public, News.publish)
		]
	});
}
"""

NOTICE_SOURCE = """package notice.board;

/** A notice, the post type `notice_board_notice`. */
@:structInit final class Notice {
	public final room = "";
}
"""

NOTICES_SOURCE = """package notice.board;

import wordpresshx.api.PostCreate;
import wordpresshx.api.PostDate;
import wordpresshx.api.PostOf;
import wordpresshx.api.PostStatus;
import wordpresshx.api.PostUpdate;
import wordpresshx.api.Posts;

/** What a request writes; a field left out stays as it is. `zone` is `utc`, or the date is on the site's clock. */
typedef Change = {
	final ?act:String;
	final ?title:String;
	final ?excerpt:String;
	final ?status:String;
	final ?date:String;
	final ?zone:String;
	final ?author:Int;
	final ?parent:Int;
	final ?image:Int;
	final ?room:String;
}

typedef Answer = {
	final result:String;
	final id:Int;
	final status:String;
	final date:PostDate;
}

/** Writes of notices for the user who sends the request, or for nobody. */
final class Notices {
	/** A new notice for ID 0; `act` can be `restore`, `unchecked` and `restore unchecked`. */
	public static function save(id:Int, body:Change):Answer {
		if (id == 0) {
			return created(Posts.create(Notice, {
				title: body.title,
				excerpt: body.excerpt,
				status: status(body.status),
				date: date(body),
				author: body.author,
				parent: body.parent,
				featuredImage: body.image,
				meta: {room: body.room}
			}));
		}
		// As code that kept the notice from before: only the write asks for a right.
		final notice:PostOf<Notice> = {
			id: id,
			status: Draft,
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
		return updated(switch body.act {
			case "restore": Posts.restore(Notice, id);
			case "restore unchecked": Posts.restoreWithoutPermissionCheck(Notice, id);
			case "unchecked": Posts.updateWithoutPermissionCheck(notice, {author: body.author, parent: body.parent, featuredImage: body.image});
			case _: Posts.update(notice, {
					title: body.title,
					excerpt: body.excerpt,
					status: status(body.status),
					date: date(body),
					author: body.author,
					parent: body.parent,
					featuredImage: body.image,
					meta: {room: body.room}
				});
		});
	}

	/** `now` and `soon` are this moment and an hour later. */
	static function date(body:Change):Null<PostDate> {
		if (body.date == null) {
			return null;
		}
		return switch body.date {
			case "now": PostDate.at(Date.now());
			case "soon": PostDate.at(DateTools.delta(Date.now(), DateTools.hours(1)));
			case text if (body.zone == "utc"): PostDate.gmt(text);
			case text: PostDate.site(text);
		};
	}

	static function status(name:Null<String>):Null<PostStatus> {
		return switch name {
			case "publish": Publish;
			case "future": Future;
			case "draft": Draft;
			case "private": Private;
			case _: null;
		};
	}

	static function created(written:PostCreate<PostOf<Notice>>):Answer {
		return switch written {
			case Created(notice): answer("created", notice);
			case Refused(reason): nothing(Std.string(reason));
			case Failed(_): nothing("failed");
		};
	}

	static function updated(written:PostUpdate<PostOf<Notice>>):Answer {
		return switch written {
			case Updated(notice): answer("updated", notice);
			case Refused(reason): nothing(Std.string(reason));
			case Failed(_): nothing("failed");
		};
	}

	static function answer(result:String, notice:PostOf<Notice>):Answer {
		return {
			result: result,
			id: notice.id,
			status: notice.status == null ? "none" : notice.status.toString(),
			date: notice.date
		};
	}

	static function nothing(result:String):Answer {
		return {
			result: result,
			id: 0,
			status: "",
			date: PostDate.none(),
			authorId: 0,
			parentId: 0,
			menuOrder: 0,
			modified: PostDate.none()
		};
	}
}
"""

NEWS_SOURCE = """package notice.board;

import wordpresshx.api.Post;
import wordpresshx.api.PostDate;
import wordpresshx.api.Posts;

typedef NewsChange = {
	final ?title:String;
	final ?categories:Array<String>;
	final ?tags:Array<String>;
}

typedef NewsAnswer = {
	final result:String;
	final id:Int;
}

/** News: WordPress's own posts, in its own categories and tags. */
final class News {
	public static function publish(id:Int, body:NewsChange):NewsAnswer {
		if (id == 0) {
			return switch Posts.create(Post, {
				title: body.title,
				status: Publish,
				terms: [{taxonomy: Category, slugs: body.categories}, {taxonomy: Tag, slugs: body.tags}]
			}) {
				case Created(post): {result: "created", id: post.id};
				case Refused(reason): {result: Std.string(reason), id: 0};
				case Failed(_): {result: "failed", id: 0};
			};
		}
		final post:Post = {
			id: id,
			type: Post,
			status: Publish,
			title: "",
			slug: "",
			link: "",
			date: PostDate.none(),
			authorId: 0,
			parentId: 0,
			menuOrder: 0,
			modified: PostDate.none()
		};
		return switch Posts.update(post, {title: body.title, terms: {taxonomy: Category, slugs: body.categories}}) {
			case Updated(_): {result: "updated", id: id};
			case Refused(reason): {result: Std.string(reason), id: 0};
			case Failed(_): {result: "failed", id: 0};
		};
	}
}
"""

DATES_SOURCE = """package notice.board;

import wordpresshx.api.PostDate;
import wordpresshx.api.PostUpdate;
import wordpresshx.api.Posts;

typedef Keep = {
	final act:String;
	final ?to:Int;
}

typedef Dated = {
	final result:String;
	final date:PostDate;
	final site:String;
	final shown:String;
	final ahead:Bool;
}

/** Reads the date of a notice, and writes it back without a change, as a plugin that edits something else does. */
final class Dates {
	/** `same` writes the date as it is, `form` as a `datetime-local` field sends it, and `copy` to the notice `to`. */
	public static function keep(id:Int, body:Keep):Null<Dated> {
		final notice = Posts.findWithoutPermissionCheck(Notice, id);
		if (notice == null) {
			return null;
		}
		final field = notice.date.siteText();
		final written = switch body.act {
			case "same": Posts.updateWithoutPermissionCheck(notice, {title: notice.title, date: notice.date});
			case "form": Posts.updateWithoutPermissionCheck(notice, {title: notice.title, date: PostDate.site(field)});
			case "copy": Posts.updateWithoutPermissionCheck(Posts.findWithoutPermissionCheck(Notice, body.to ?? 0), {date: notice.date});
			case _: Updated(notice);
		};
		return {
			result: switch written {
				case Updated(_): "updated";
				case Refused(reason): Std.string(reason);
				case Failed(failure): failure.code;
			},
			date: notice.date,
			site: field,
			shown: notice.date.formatDate() + ", " + notice.date.formatTime() + ", " + notice.date.formatDate("D e"),
			ahead: notice.date > PostDate.at(Date.now())
		};
	}
}
"""

SOURCES = {"Dates.hx": DATES_SOURCE, "Site.hx": SITE, "Notice.hx": NOTICE_SOURCE, "Notices.hx": NOTICES_SOURCE, "News.hx": NEWS_SOURCE}

# Test harness only: what another plugin can make of the post type or of a user's rights, for a request that asks for it.
MU_PLUGIN = """<?php
foreach ( glob( WP_PLUGIN_DIR . '/notice-board/private/wordpresshx/runtime/wphx_internal/*/wordpresshx/api/_php/Php*.php' ) as $file ) {
	function_exists( 'opcache_invalidate' ) && opcache_invalidate( $file, true );
}
switch ( $_SERVER['HTTP_X_LANE'] ?? '' ) {
	case 'flat':
		add_filter( 'register_post_type_args', static fn( $args, $type ) => 'notice_board_notice' === $type ? array( 'hierarchical' => false ) + $args : $args, 10, 2 );
		break;
	case 'no-thumbnail':
		add_action( 'init', static fn() => remove_post_type_support( 'notice_board_notice', 'thumbnail' ), 99 );
		break;
	case 'no-private':
		add_filter( 'user_has_cap', static fn( $has ) => array( 'edit_private_posts' => false ) + $has );
		break;
	case 'missed':
		// The time of a scheduled post passed and no cron job ran.
		add_action( 'rest_api_init', static function () {
			global $wpdb;
			$wpdb->update( $wpdb->posts, array( 'post_date' => '2026-01-05 09:00:00', 'post_date_gmt' => '2026-01-05 15:00:00' ), array( 'post_title' => 'Missed' ) );
			wp_cache_flush();
		} );
		break;
	case 'media-trash':
		add_filter( 'rest_attachment_trashable', '__return_true' );
		break;
}
"""

# The site's clock of one request, such as `zone:America/New_York` or `zone:5.5`, with a French July; and what the database
# holds, where core's REST API converts or fills in.
MU_PLUGIN += """
if ( str_starts_with( $_SERVER['HTTP_X_LANE'] ?? '', 'zone:' ) ) {
	$zone = substr( $_SERVER['HTTP_X_LANE'], 5 );
	add_filter( 'pre_option_timezone_string', static fn() => is_numeric( $zone ) ? '' : $zone );
	add_filter( 'pre_option_gmt_offset', static fn() => is_numeric( $zone ) ? $zone : false );
	add_action( 'init', static function () {
		$GLOBALS['wp_locale']->month['07'] = 'juillet';
	} );
}
add_action( 'rest_api_init', static fn() => register_rest_route( 'lane/v1', '/columns', array(
	'methods'             => 'GET',
	'permission_callback' => '__return_true',
	'callback'            => static function () {
		global $wpdb;
		return $wpdb->get_results( "SELECT ID, post_status, post_date, post_date_gmt FROM $wpdb->posts WHERE post_type = 'notice_board_notice'" );
	},
) ) );
"""

DATE, AUTHOR, PARENT, IMAGE, WRITES = (f"Php{name}.php" for name in ("DateField", "AuthorField", "ParentField", "ImageField", "TypedWrites"))

# The writes that must change nothing: (what stops them, its check in the generated PHP as file, text and what a copy without
# it has there, the writes as user, notice, body, what MU_PLUGIN does, the reason, and what the copy answers). A notice is a
# name of `posts` in `check`, or "" for a new one, and a text such as "{image}" in a body is the ID of that name.
REFUSED = (
    (
        "no publish_post for a date",
        (DATE, r'\\current_user_can\("publish_post", \$write->postId\)', "true"),
        (("writer", "draft", {"date": "2026-01-05T09:00"}, "", "NotAllowed", "updated"),),
    ),
    (
        "no publish_posts for the date of a new post",
        (DATE, r'PhpTypedWrites::typeAllows\(\$write->postType, "publish_posts"\)', "true"),
        (("writer", "", {"title": "Mine", "date": "2026-01-05T09:00"}, "", "NotAllowed", "created"),),
    ),
    (
        "no edit_others_posts for another author",
        (AUTHOR, r'PhpTypedWrites::typeAllows\(\$write->postType, "edit_others_posts"\)', "true"),
        (
            # Which user exists is not told either.
            ("writer", "draft", {"author": 99999}, "", "NotAllowed", "WrongAuthor"),
            ("writer", "", {"title": "Theirs", "author": "{other}"}, "", "NotAllowed", "created"),
            ("writer", "draft", {"title": "Theirs", "author": "{other}"}, "", "NotAllowed", "updated"),
        ),
    ),
    (
        "no edit_private_posts for the meta of another author's private post",
        (AUTHOR, r'PhpTypedWrites::typeAllows\(\$write->postType, "edit_private_posts"\)', "true"),
        # The post is there and its meta is not.
        (("editor", "", {"title": "Half", "status": "private", "author": "{writer}", "room": "a"}, "no-private", "NotAllowed", "failed"),),
    ),
    (
        "an author who may not write",
        (AUTHOR, r"!\\user_can\(\$this->author, \$capability\)", "false"),
        (("editor", "draft", {"author": "{subscriber}"}, "", "WrongAuthor", "updated"),),
    ),
    (
        "an author who does not exist",
        (AUTHOR, r"!\\boolval\(\\get_userdata\(\$this->author\)\)", "false"),
        (("editor", "draft", {"act": "unchecked", "author": 99999}, "", "WrongAuthor", "updated"),),
    ),
    (
        "a text that is no date",
        (DATE, r"!PostDate_Impl_::isSet\(\$this->date\)", "false"),
        (
            ("editor", "draft", {"title": "Dated", "date": "2026-02-30T09:00"}, "", "InvalidDate", "failed"),
            ("editor", "draft", {"title": "Dated", "date": "next week"}, "", "InvalidDate", "failed"),
            ("editor", "draft", {"title": "Dated", "date": "2026-01-05T09:00+02:00", "zone": "utc"}, "", "InvalidDate", "failed"),
        ),
    ),
    (
        "a scheduled post whose date has come",
        # WordPress publishes it.
        (DATE, r"\(\$write->status === \"future\"\) && !", "false && !"),
        (
            ("editor", "", {"title": "Late", "status": "future", "date": "2026-01-05T09:00"}, "", "DatePassed", "failed"),
            ("editor", "scheduled", {"date": "now"}, "", "DatePassed", "updated"),
        ),
    ),
    (
        "a published post whose date is ahead",
        # WordPress schedules it.
        (DATE, r"\(\$write->status === \"publish\"\) && ", "false && "),
        (
            ("editor", "", {"title": "Early", "status": "publish", "date": "2037-01-05T09:00"}, "", "DateAhead", "failed"),
            ("editor", "published", {"date": "soon"}, "", "DateAhead", "updated"),
        ),
    ),
    (
        "a post that is published with a stored date ahead",
        # WordPress keeps the date, and schedules the post.
        (WRITES, r"&& PhpTypedWrites::ahead\(\$before\)", "&& false"),
        (
            ("editor", "dated", {"title": "Out", "status": "publish"}, "", "DateAhead", "failed"),
            ("editor", "waiting", {"title": "Out", "status": "publish"}, "", "DateAhead", "failed"),
        ),
    ),
    (
        "a scheduled post whose stored date has come",
        # WordPress publishes the post, which is not what was asked.
        (WRITES, r"!PhpTypedWrites::ahead\(\$before\)", "false"),
        (("editor", "missed", {"title": "Missed", "status": "future"}, "missed", "DatePassed", "failed"),),
    ),
    (
        "a parent on a type without parents",
        (PARENT, r"!\\is_post_type_hierarchical\(\$write->postType\)", "false"),
        (("editor", "draft", {"parent": "{published}"}, "flat", "WrongParent", "updated"),),
    ),
    (
        "a parent that the user may not read",
        (PARENT, r"\$write->checked", "false"),
        (("writer", "draft", {"parent": "{private}"}, "", "WrongParent", "updated"),),
    ),
    (
        "a parent of another type, in the trash or not there",
        (PARENT, r"\$found === null", "false"),
        (
            ("editor", "draft", {"parent": "{news}"}, "", "WrongParent", "updated"),
            ("editor", "draft", {"act": "unchecked", "parent": "{gone}"}, "", "WrongParent", "updated"),
            ("editor", "draft", {"parent": 99999}, "", "WrongParent", "updated"),
            ("editor", "draft", {"parent": -1}, "", "WrongParent", "failed"),
        ),
    ),
    (
        "a parent below the post",
        # WordPress stores no parent.
        (PARENT, r"if \(\$above\)", "if (false)"),
        (
            ("editor", "published", {"title": "Loop", "parent": "{published}"}, "", "WrongParent", "failed"),
            ("editor", "published", {"title": "Loop", "parent": "{below}"}, "", "WrongParent", "failed"),
            ("editor", "published", {"title": "Loop", "parent": "{lowest}"}, "", "WrongParent", "failed"),
        ),
    ),
    (
        "an image on a type without images",
        (IMAGE, r'\\post_type_supports\(\$write->postType, "thumbnail"\)', "true"),
        (("editor", "draft", {"title": "Seen", "image": "{image}"}, "no-thumbnail", "WrongImage", "updated"),),
    ),
    (
        "an image that the user may not read",
        (IMAGE, r'\\current_user_can\("read_post", \$this->image\)', "true"),
        (("writer", "draft", {"title": "Seen", "image": "{hidden}"}, "", "WrongImage", "updated"),),
    ),
    (
        "an image in the trash",
        (IMAGE, r'PhpPosts::text\(PhpPosts::field\(\$fields, "post_status"\)\) !== "trash"', "true"),
        (("editor", "draft", {"title": "Seen", "image": "{trashed}"}, "", "WrongImage", "updated"),),
    ),
    (
        "a file that is no image",
        # WordPress takes the featured image away.
        (IMAGE, r'PhpPosts::text\(\\wp_get_attachment_image\(\$this->image, "thumbnail"\)\) !== ""', "true"),
        (("editor", "draft", {"title": "Seen", "image": "{file}"}, "", "WrongImage", "failed"),),
    ),
    (
        "no delete_post for a post in the trash",
        (WRITES, r'!\\current_user_can\("delete_post", \$postId\)', "false"),
        (
            ("writer", "gone", {"act": "restore"}, "", "NotAllowed", "updated"),
            (None, "gone too", {"act": "restore"}, "", "NotAllowed", "updated"),
        ),
    ),
    (
        "a post that is not in the trash",
        # WordPress does nothing, so the copy says that it is restored.
        (WRITES, r'PhpPosts::text\(PhpPosts::field\(\$fields, "post_status"\)\) !== "trash"', "false"),
        (("editor", "published", {"act": "restore"}, "", "NotInTrash", "updated"),),
    ),
    (
        "a post of another type in the trash",
        (WRITES, r'\(PhpPosts::text\(PhpPosts::field\(\$fields, "post_type"\)\) !== \$postType\)', "false"),
        (
            # The post is then no notice, so there is none to give back.
            ("editor", "old news", {"act": "restore"}, "", "NotAllowed", "failed"),
            ("editor", "older news", {"act": "restore unchecked"}, "", "NoSuchPost", "failed"),
        ),
    ),
)

# Posts whose date is written back: the site's clock, the status, and the date in the database, on the site's clock and in
# UTC; then the date in UTC that a form gives it, which has the same text for both hours 1:30 of the night in autumn; and
# what the plugin shows.
NEW_YORK, INDIA, UTC = "zone:America/New_York", "zone:5.5", "zone:UTC"
ZONES = (
    # In spring, 02:30 is no time in New York; here it is one in UTC.
    (NEW_YORK, "publish", "2026-03-07 21:30:00", "2026-03-08 02:30:00", None, "March 7, 2026, 9:30 pm, Sat America/New_York"),
    (NEW_YORK, "publish", "2026-03-08 03:00:00", "2026-03-08 07:00:00", None, "March 8, 2026, 3:00 am, Sun America/New_York"),
    (NEW_YORK, "publish", "2025-11-02 01:30:00", "2025-11-02 05:30:00", None, "November 2, 2025, 1:30 am, Sun America/New_York"),
    (NEW_YORK, "publish", "2025-11-02 01:30:15", "2025-11-02 06:30:15", "2025-11-02 05:30:15", "November 2, 2025, 1:30 am, Sun America/New_York"),
    (NEW_YORK, "future", "2037-07-04 09:00:00", "2037-07-04 13:00:00", None, "juillet 4, 2037, 9:00 am, Sat America/New_York"),
    (NEW_YORK, "future", "2037-12-01 09:00:00", "2037-12-01 14:00:00", None, "December 1, 2037, 9:00 am, Tue America/New_York"),
    (INDIA, "publish", "2026-01-05 09:00:07", "2026-01-05 03:30:07", None, "January 5, 2026, 9:00 am, Mon +05:30"),
    (INDIA, "future", "2037-07-05 02:00:00", "2037-07-04 20:30:00", None, "juillet 5, 2037, 2:00 am, Sun +05:30"),
    (UTC, "publish", "2026-01-05 09:00:00", "2026-01-05 09:00:00", None, "January 5, 2026, 9:00 am, Mon UTC"),
    (UTC, "future", "2037-07-04 13:00:00", "2037-07-04 13:00:00", None, "juillet 4, 2037, 1:00 pm, Sat UTC"),
)
ZEROS = "0000-00-00 00:00:00"

# A 1 by 1 PNG, and a file that has no picture.
PNG = base64.b64decode("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==")
TEXT_FILE = b"Just a text, which WordPress has no picture of.\n"

EXCERPT = "O'Brien \\ \"24\" <b onclick=\"x()\">a\\b</b><script>alert(1)</script>"
# What wp_filter_post_kses leaves for a user without unfiltered_html.
FILTERED = "O'Brien \\ \"24\" <b>a\\b</b>alert(1)"


def require(condition: bool, message: str) -> None:
    if not condition:
        raise SystemExit(message)


def check(site, plugin: Path, scratch: Path, users: dict[str, dict[str, object]], rest, content, without) -> dict[str, object]:
    """Every check above; `rest` asks the REST API as a user, `content` is a digest of all posts, and `without` that of plugin-content-reads.py."""
    base_url = f"http://127.0.0.1:{site.port()}"
    core = f"/wp/v2/{NOTICE}"
    admin = users["administrator"]

    def same(got: object, wanted: object, what: str) -> None:
        require(got == wanted, f"{what}: {got!r}, not {wanted!r}")

    def ask(user: str | None, path: str, body: dict[str, object], lane: str = "") -> dict[str, object]:
        status, answer = rest(base_url, "POST", f"/{SLUG}/v1/{path}", user and users[user], body, lane)
        require(status == 200, f"{path} answered {status} to {body!r}: {answer!r}")
        return answer

    def made(path: str, body: dict[str, object], user: str = "administrator") -> int:
        status, created = rest(base_url, "POST", path, users[user], body)
        require(status == 201, f"creating {body!r} answered {status}: {created!r}")
        return created["id"]

    def stored(post: int, *names: str, path: str = core) -> tuple[object, ...]:
        status, shown = rest(base_url, "GET", f"{path}/{post}?context=edit", admin)
        require(status == 200, f"reading {post} answered {status}: {shown!r}")
        return tuple(shown[name]["raw"] if name in ("title", "excerpt") else shown[name] for name in names)

    def upload(name: str, kind: str, data: bytes, parent: int = 0) -> int:
        token = base64.b64encode(f"{admin['login']}:{admin['password']}".encode()).decode()
        headers = {"Content-Type": kind, "Content-Disposition": f"attachment; filename={name}", "Authorization": "Basic " + token}
        request = urllib.request.Request(f"{base_url}/?rest_route=/wp/v2/media&post={parent}", data=data, headers=headers, method="POST")
        with urllib.request.urlopen(request, timeout=30) as response:
            answer = response.read()
        require(answer.startswith(b"{"), f"uploading {name} answered {answer!r}")
        return json.loads(answer)["id"]

    # Six hours behind UTC in January.
    status, settings = rest(base_url, "POST", "/wp/v2/settings", admin, {"timezone": "America/Chicago"})
    same((status, settings.get("timezone")), (200, "America/Chicago"), "the site's time zone")

    ids = {name: users[name]["id"] for name in ("writer", "other", "subscriber", "editor")}
    posts = {
        "draft": made(core, {"title": "Draft", "status": "draft"}, "writer"),
        "published": made(core, {"title": "Top", "status": "publish"}),
        "private": made(core, {"title": "Private", "status": "private"}),
        "news": made("/wp/v2/posts", {"title": "News", "status": "publish"}),
    }
    posts["dated"] = made(core, {"title": "Dated", "status": "draft", "date": "2037-01-05T09:00:00"})
    posts["waiting"] = made(core, {"title": "Waiting", "status": "future", "date": "2037-01-05T09:00:00"})
    posts["missed"] = made(core, {"title": "Missed", "status": "future", "date": "2037-01-05T09:00:00"})
    posts["below"] = made(core, {"title": "Below", "status": "publish", "parent": posts["published"]})
    posts["lowest"] = made(core, {"title": "Lowest", "status": "draft", "parent": posts["below"]})
    posts["image"] = upload("notice.png", "image/png", PNG)
    posts["hidden"] = upload("hidden.png", "image/png", PNG, posts["private"])
    posts["trashed"] = upload("trashed.png", "image/png", PNG)
    posts["file"] = upload("notice.txt", "text/plain", TEXT_FILE)
    same(rest(base_url, "DELETE", f"/wp/v2/media/{posts['trashed']}", admin, None, "media-trash")[0], 200, "moving an image to the trash")
    for name, path in (("gone", core), ("gone too", core), ("old news", "/wp/v2/posts"), ("older news", "/wp/v2/posts")):
        posts[name] = made(path, {"title": name, "status": "publish"})
        same(rest(base_url, "DELETE", f"{path}/{posts[name]}", admin)[0], 200, f"moving {name} to the trash")

    # Every field of a new post, for an editor. The date is on the site's clock, and the answer in UTC.
    everything = {
        "title": "Party", "excerpt": EXCERPT, "status": "future", "date": "2037-01-05T09:00", "author": ids["writer"],
        "parent": posts["below"], "image": posts["image"], "room": "Hall",
    }  # fmt: skip
    new = ask("administrator", "notices/0", everything)
    posts["scheduled"] = new.pop("id")
    same(new, {"result": "created", "status": "future", "date": "2037-01-05T15:00:00Z"}, "the answer for a post with every field")
    fields = ("status", "date", "date_gmt", "author", "parent", "featured_media", "excerpt")
    same(
        stored(posts["scheduled"], *fields),
        ("future", "2037-01-05T09:00:00", "2037-01-05T15:00:00", ids["writer"], posts["below"], posts["image"], EXCERPT),
        "a post with every field",
    )
    # Each field alone leaves the others as they are; 0 takes the parent and the image away.
    changes = (
        ({"date": "2036-07-05T09:00:30.5Z", "zone": "utc"}, {"date": "2036-07-05T04:00:30", "date_gmt": "2036-07-05T09:00:30"}),
        ({"author": ids["other"]}, {"author": ids["other"]}),
        ({"parent": 0}, {"parent": 0}),
        ({"parent": posts["published"]}, {"parent": posts["published"]}),
        ({"image": 0}, {"featured_media": 0}),
        ({"image": posts["image"]}, {"featured_media": posts["image"]}),
        ({"excerpt": ""}, {"excerpt": ""}),
        ({"status": "publish", "date": "2026-01-05 09:00"}, {"status": "publish", "date": "2026-01-05T09:00:00", "date_gmt": "2026-01-05T15:00:00"}),
    )
    shown = dict(zip(fields, stored(posts["scheduled"], *fields)))
    party = made(core, {"title": "Moved", "status": "draft"})
    same(ask("administrator", f"notices/{party}", {**everything, "title": "Moved"})["result"], "updated", "an update with every field")
    same(dict(zip(fields, stored(party, *fields))), shown, "a post after an update with every field")
    for body, changed in changes:
        shown.update(changed)
        same(ask("administrator", f"notices/{party}", body)["result"], "updated", f"the update {body!r}")
        same(dict(zip(fields, stored(party, *fields))), shown, f"the post after {body!r}")
    # This moment is published, and an hour from now scheduled.
    for date, state in (("now", "publish"), ("soon", "future")):
        same(ask("editor", "notices/0", {"title": date, "status": state, "date": date})["status"], state, f"a post with the date {date}")

    # A draft keeps the date that it is given, and has none before; a contributor writes what needs no other right.
    same(ask("editor", f"notices/{posts['lowest']}", {"date": "2037-03-01T08:00"})["date"], "2037-03-01T14:00:00Z", "the date of a draft")
    same(ask("editor", f"notices/{posts['lowest']}", {"title": "Lowest still"})["date"], "2037-03-01T14:00:00Z", "the date of a draft after a save")
    own = {"title": "Mine", "excerpt": EXCERPT, "author": ids["writer"], "parent": posts["published"], "image": posts["image"]}
    mine = ask("writer", "notices/0", own)
    same((mine["result"], mine["status"]), ("created", "draft"), "a contributor's notice")
    same(
        stored(mine["id"], "author", "parent", "featured_media", "excerpt"),
        (ids["writer"], posts["published"], posts["image"], FILTERED),
        "a contributor's notice as it is stored",
    )

    # WordPress's own categories and tags: by slug, all of them away, and the default category for a new post without one.
    events = made("/wp/v2/categories", {"name": "Events"})
    summer = made("/wp/v2/tags", {"name": "Summer"})
    status, listed = rest(base_url, "GET", "/wp/v2/categories?slug=uncategorized", None)
    same((status, len(listed)), (200, 1), "the default category")
    default = listed[0]["id"]

    def news(user: str | None, post: int, body: dict[str, object], result: str) -> int:
        answer = ask(user, f"news/{post}", body)
        same(answer["result"], result, f"the news {body!r} for {user}")
        return answer["id"]

    for body, categories, tags in (
        ({"title": "Fair", "categories": ["events"], "tags": ["summer"]}, [events], [summer]),
        ({"title": "Plain"}, [default], []),
        ({"title": "None", "categories": []}, [], []),
    ):
        posts[body["title"]] = news("editor", 0, body, "created")
        same(stored(posts[body["title"]], "categories", "tags", path="/wp/v2/posts"), (categories, tags), f"the terms of the news {body!r}")
    for body, categories in (({"categories": []}, []), ({"title": "Fair again"}, [default])):
        news("editor", posts["Fair"], body, "updated")
        same(stored(posts["Fair"], "categories", "tags", path="/wp/v2/posts"), (categories, [summer]), f"the terms after {body!r}")
    for user, reason in (("editor", "NoSuchTerm(nowhere,category)"), ("writer", "NotAllowed"), (None, "NotAllowed")):
        news(user, 0, {"title": "x", "categories": ["nowhere"]}, reason)

    # A post comes back from the trash as a draft with its fields, for its author too.
    same(rest(base_url, "DELETE", f"{core}/{mine['id']}", users["writer"])[0], 200, "moving the contributor's notice to the trash")
    back = ask("writer", f"notices/{mine['id']}", {"act": "restore"})
    # A draft without a date of its own has that of its last save.
    same((back["result"], back["id"], back["status"]), ("updated", mine["id"], "draft"), "the restored notice")
    same(stored(mine["id"], "status", "parent", "featured_media"), ("draft", posts["published"], posts["image"]), "the restored notice as it is stored")
    same(ask(None, f"notices/{posts['gone too']}", {"act": "restore unchecked"})["status"], "draft", "a notice restored for nobody")
    same(rest(base_url, "DELETE", f"{core}/{posts['gone too']}", admin)[0], 200, "moving a notice to the trash again")

    def columns(post: int) -> tuple[str, str, str]:
        status, rows = rest(base_url, "GET", "/lane/v1/columns", None)
        require(status == 200, f"the columns answered {status}: {rows!r}")
        return next((row["post_status"], row["post_date"], row["post_date_gmt"]) for row in rows if int(row["ID"]) == post)

    def keep(post: int, act: str, lane: str, **more: int) -> dict[str, object]:
        return ask(None, f"dates/{post}", {"act": act, **more}, lane)

    # A date that is read and written back stays, also in the database.
    for lane, state, local, gmt, formed, shown_date in ZONES:
        status, new = rest(base_url, "POST", core, admin, {"title": "Kept", "status": state, "date_gmt": gmt.replace(" ", "T")}, lane)
        same((status, columns(new["id"])), (201, (state, local, gmt)), f"the post of {gmt} in {lane}")
        site_text = local.replace(" ", "T").removesuffix(":00")
        answer = {"result": "updated", "date": gmt.replace(" ", "T") + "Z", "site": site_text, "shown": shown_date, "ahead": state == "future"}
        same(keep(new["id"], "same", lane), answer, f"the date of {gmt} in {lane}")
        same(columns(new["id"]), (state, local, gmt), f"{gmt} in {lane}, written back")
        same(keep(new["id"], "form", lane), answer, f"the date of {gmt} in {lane} from a form")
        same(columns(new["id"]), (state, local, formed or gmt), f"{gmt} in {lane}, written back from a form")

    # A draft without a date has none, and gets none from its own date, an empty field or another such draft.
    undated = {"result": "updated", "date": "", "site": "", "shown": ", , ", "ahead": False}
    for lane in (NEW_YORK, INDIA, UTC):
        same(keep(posts["draft"], "same", lane), undated, f"the date of a draft in {lane}")
        same(keep(posts["draft"], "form", lane), {**undated, "result": "InvalidDate"}, f"the empty date of a form in {lane}")
        same((columns(posts["draft"])[0], columns(posts["draft"])[2]), ("draft", ZEROS), f"a draft in {lane}, written back")
    dated = columns(posts["dated"])
    same(keep(posts["draft"], "copy", "", to=posts["dated"])["result"], "updated", "no date copied to a draft")
    same(columns(posts["dated"]), dated, "a draft after no date was copied to it")
    same(keep(posts["dated"], "copy", "", to=posts["lowest"])["result"], "updated", "a date copied to another draft")
    same(columns(posts["lowest"]), dated, "a draft after a date was copied to it")

    # A post keeps its own local date when the site has moved to another zone, and its author may write the date that it has.
    def moved_away() -> tuple[str, str, str]:
        same(keep(posts["dated"], "same", INDIA)["result"], "updated", "a date written back in another zone")
        return columns(posts["dated"])

    same(moved_away(), dated, "a date after the site moved to another zone")
    same(without(site, plugin, scratch, DATE, r"if \(!\$this->kept\)", "if (true)", 1, moved_away)[1], "2037-01-05 20:30:00", "without the date that stays, the local date")

    # The same on copies of the plugin with what it did before: a draft's date is that of its last save, and a text in UTC
    # is taken for one on the site's clock.
    def written_back(post: int, act: str) -> str:
        keep(post, act, "")
        return columns(post)[2]

    old = made(core, {"title": "Old", "status": "draft"})
    fixed = without(site, plugin, scratch, "PhpPosts.php", r'\(\$status !== "draft"\) && \(\$status !== "pending"\)', "true", 1, lambda: written_back(old, "same"))
    require(fixed != ZEROS, "a draft's date of its last save, written back, did not give it a date")
    kept = made(core, {"title": "Shifted", "status": "future", "date": "2037-01-05T09:00:00"})
    same(written_back(kept, "form"), "2037-01-05 15:00:00", "a date from a form")
    text = r'\\get_date_from_gmt\(PhpPostDates::column\(\$date\), "[^"]*"\)'
    shifted = without(site, plugin, scratch, "PhpPostDates.php", text, "PhpPostDates::column($date)", 1, lambda: written_back(kept, "form"))
    same(shifted, "2037-01-05 21:00:00", "a date in UTC, taken for one on the site's clock")

    def body_of(body: dict[str, object]) -> dict[str, object]:
        known = {**posts, **ids}
        return {name: known[value[1:-1]] if isinstance(value, str) and value.startswith("{") else value for name, value in body.items()}

    def answers(writes) -> list[object]:
        return [ask(user, f"notices/{posts[where] if where else 0}", body_of(body), lane)["result"] for user, where, body, lane, *_ in writes]

    ask("editor", "notices/0", {"act": "none", "date": "none"}, "missed")
    same(columns(posts["missed"])[2], "2026-01-05 15:00:00", "the date of a scheduled post that WordPress missed")
    before = content()
    for name, _check, writes in REFUSED:
        same(answers(writes), [write[4] for write in writes], f"{name}: the writes")
    # A status needs its right before the date is looked at.
    same(ask("writer", "notices/0", {"title": "Mine", "status": "future", "date": "2037-01-05T09:00"})["result"], "NotAllowed", "a contributor's scheduled post")
    same(content(), before, "the posts after the refused writes")
    for name, (file, pattern, weaker), writes in REFUSED:
        through = without(site, plugin, scratch, file, pattern, weaker, 1, lambda: answers(writes))
        same(through, [write[5] for write in writes], f"without the check for {name}, the writes")
        for post, body in (("draft", {"author": ids["writer"], "featured_media": 0}), ("published", {"status": "publish", "date": "2026-01-05T09:00:00"})):
            same(rest(base_url, "POST", f"{core}/{posts[post]}", admin, {"parent": 0, **body})[0], 200, f"setting {post} back")

    # The excerpt is slashed once.
    without(site, plugin, scratch, "PhpExcerptField.php", r"\\wp_slash\(\$this->excerpt\)", "$this->excerpt", 1, lambda: ask("administrator", f"notices/{party}", {"excerpt": EXCERPT}))
    same(stored(party, "excerpt"), (re.sub(r"\\", "", EXCERPT),), "an unslashed excerpt")
    status, _settings = rest(base_url, "POST", "/wp/v2/settings", admin, {"timezone": "UTC"})
    same(status, 200, "the time zone set back")
    return {"refusedWithout": [name for name, *_ in REFUSED]}
