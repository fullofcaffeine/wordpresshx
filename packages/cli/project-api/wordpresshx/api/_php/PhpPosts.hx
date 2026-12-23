package wordpresshx.api._php;

#if php
import php.NativeAssocArray;
import wordpresshx.api._php.Native;
import wordpresshx.api.Post;
import wordpresshx.api.PostStatus;
import wordpresshx.api.PostType;

/*
	This is not a doc comment, which Haxe would copy into every plugin that
	reads posts.

	`Posts` on PHP: WordPress's `get_posts` and `get_post`, with every value
	narrowed (see `NativeValue`) before it becomes a `Post`.

	A value that does not fit is dropped or replaced, never passed on:

	- a result of `get_posts` that is not an array reads as no posts;
	- an item that is not a `WP_Post` is skipped (`get` returns null);
	- so is a post whose `ID` is not a PHP int from 1 to 2147483647;
	- so is a post whose type is not in `PostType` or whose status is not in
	  `PostStatus`: `get_post` returns attachments, revisions, menu items,
	  trashed posts and every other type and status;
	- so is a post whose status is not `publish`, unless
	  `current_user_can('read_post', id)`;
	- a title or slug that is not a string, or that other code unset, reads
	  as `""`.

	A query for a status other than `Publish` passes WP_Query's `perm`
	argument, so the database returns only posts the user may read and
	`limit` counts them. A filter can still remove posts after the query, so
	a query can return fewer than `limit` posts.
 */
final class PhpPosts {
	static inline final INT_MAX = 2147483647;
	static inline final NO_DATE = "0000-00-00 00:00:00";

	public static function query(type:PostType, status:PostStatus, limit:Int):Array<Post> {
		final args = new NativeAssocArray<String>();
		args["post_type"] = type.toString();
		args["post_status"] = status.toString();
		args["numberposts"] = Std.string(limit);
		args["orderby"] = "date";
		args["order"] = "DESC";
		// WP_Query's own permission filter narrows the SQL query, so `limit`
		// counts posts the user may read: `editable` keeps another author's
		// draft, pending or scheduled post only for a user who can edit others'
		// posts, and `readable` keeps another author's private post only for a
		// user who can read private posts. The read check below still runs.
		switch status {
			case Publish:
			case Private:
				args["perm"] = "readable";
			case Draft | Pending | Future:
				args["perm"] = "editable";
		}
		final found = Native.get_posts(args);
		final posts:Array<Post> = [];
		if (!Native.is_array(found)) {
			return posts;
		}
		for (value in Native.array_values(found)) {
			final post = read(value);
			if (post != null) {
				posts.push(post);
			}
		}
		return posts;
	}

	public static function get(id:Int):Null<Post> {
		return read(Native.get_post(id));
	}

	/** The post or page that `value` holds, narrowed as above, or null. `PhpTypedReads.listCore` reads its posts with it too. */
	public static function read(value:NativeValue):Null<Post> {
		final post = Std.downcast(value, WpPost);
		if (post == null) {
			return null;
		}
		final fields = Native.get_object_vars(post);
		final rawId = field(fields, "ID");
		if (!Native.is_int(rawId)) {
			return null;
		}
		final id = Native.intval(rawId);
		final type = postType(field(fields, "post_type"));
		final status = postStatus(field(fields, "post_status"));
		if (id < 1 || id > INT_MAX || type == null || status == null) {
			return null;
		}
		if (status != PostStatus.Publish && !Native.current_user_can("read_post", id)) {
			return null;
		}
		return record(id, type, status, fields);
	}

	/** The `Post` of a post whose ID, type and status are narrowed, whoever may read it. */
	public static function record(id:Int, type:PostType, status:PostStatus, fields:NativeAssocArray<NativeValue>):Post {
		return {
			id: id,
			type: type,
			status: status,
			title: text(field(fields, "post_title")),
			slug: text(field(fields, "post_name")),
			// WordPress makes its rewrite rules' object, which get_permalink of a page needs, right before this action.
			link: Native.did_action("setup_theme") > 0 ? link(id) : "",
			dateGmt: dateGmt(fields)
		};
	}

	/** The post's URL, or `""` when WordPress gives none. */
	public static function link(id:Int):String {
		return text(Native.get_permalink(id));
	}

	/**
		The date as core REST's `date_gmt`: `post_date_gmt`, or for a draft
		without one `get_gmt_from_date(post_date)`, then `mysql_to_rfc3339`;
		`""` for no date.
	**/
	public static function dateGmt(fields:NativeAssocArray<NativeValue>):String {
		var gmt = text(field(fields, "post_date_gmt"));
		if (gmt == NO_DATE) {
			gmt = text(Native.get_gmt_from_date(text(field(fields, "post_date"))));
		}
		if (gmt == NO_DATE || gmt == "") {
			return "";
		}
		return text(Native.mysql_to_rfc3339(gmt));
	}

	/** The property, or null when the post has no such property set. */
	public static function field(fields:NativeAssocArray<NativeValue>, name:String):Null<NativeValue> {
		return Native.array_key_exists(name, fields) ? fields[name] : null;
	}

	/** The type that `value` names, or null for any other. */
	public static function postType(value:NativeValue):Null<PostType> {
		return switch text(value) {
			case "post": PostType.Post;
			case "page": PostType.Page;
			case _: null;
		};
	}

	/** The status that `value` names, or null for text outside `PostStatus` or a value that is not text. */
	public static function postStatus(value:NativeValue):Null<PostStatus> {
		return switch text(value) {
			case "publish": PostStatus.Publish;
			case "future": PostStatus.Future;
			case "draft": PostStatus.Draft;
			case "pending": PostStatus.Pending;
			case "private": PostStatus.Private;
			case _: null;
		};
	}

	/** The text, or `""` for a value that is not text. */
	public static function text(value:NativeValue):String {
		return Native.is_string(value) ? Native.strval(value) : "";
	}
}
#end
