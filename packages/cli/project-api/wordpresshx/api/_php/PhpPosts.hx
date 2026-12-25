package wordpresshx.api._php;

#if php
import php.NativeAssocArray;
import wordpresshx.api._php.Native;
import wordpresshx.api.Post;
import wordpresshx.api.PostDate;
import wordpresshx.api.PostStatus;
import wordpresshx.api.PostType;

/*
	This is not a doc comment, which Haxe would copy into every plugin that
	reads posts.

	The record of a blog post or a page, with every value narrowed (see
	`NativeValue`) before it becomes a `Post`.

	A value that does not fit is dropped or replaced, never passed on:

	- an item that is not a `WP_Post` is skipped;
	- so is a post whose `ID` is not a PHP int from 1 to 2147483647;
	- so is a post whose type is not in `PostType` or whose status is not in
	  `PostStatus`: `get_post` returns attachments, revisions, menu items,
	  trashed posts and every other type and status;
	- so is a post whose status is not `publish`, unless
	  `current_user_can('read_post', id)`;
	- a title or slug that is not a string, or that other code unset, reads
	  as `""`.
 */
final class PhpPosts {
	static inline final INT_MAX = 2147483647;
	static inline final NO_DATE = "0000-00-00 00:00:00";

	/* The post or page that `value` holds, narrowed as above, or null. `PhpTypedReads.listCore` reads its posts with it too. */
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

	/* The `Post` of a post whose ID, type and status are narrowed, whoever may read it. */
	public static function record(id:Int, type:PostType, status:PostStatus, fields:NativeAssocArray<NativeValue>):Post {
		return {
			id: id,
			type: type,
			status: status,
			title: text(field(fields, "post_title")),
			slug: text(field(fields, "post_name")),
			// WordPress makes its rewrite rules' object, which get_permalink of a page needs, right before this action.
			link: Native.did_action("setup_theme") > 0 ? link(id) : "",
			date: date(status, fields),
			authorId: whole(field(fields, "post_author")),
			parentId: whole(field(fields, "post_parent")),
			menuOrder: whole(field(fields, "menu_order")),
			modified: modified(fields)
		};
	}

	/* The posts whose URL is being read, the innermost last. */
	static final linking:Array<Int> = [];

	/*
		The post's URL, or `""` when WordPress gives none.

		WordPress runs filters while it makes the URL, such as
		`post_type_link` and `get_post_status`. A callback of one that reads
		the same post would ask for the URL again, without end, so that read
		gets `""`: the URL is not known yet. The read outside gets all of it.
	 */
	public static function link(id:Int):String {
		if (linking.contains(id)) {
			return "";
		}
		linking.push(id);
		try {
			final url = text(Native.get_permalink(id));
			linking.pop();
			return url;
		} catch (error:php.Throwable) {
			linking.pop();
			throw error;
		}
	}

	/*
		The date of `post_date_gmt`. WordPress keeps zeros there for a draft or a pending post that
		nobody gave a date, whose `post_date` is only that of its last save: such a post has none. For
		another status, zeros come from other code, and the date on the site's clock counts, as in core REST.
	 */
	public static function date(status:PostStatus, fields:NativeAssocArray<NativeValue>):PostDate {
		return moment(fields, "post_date", status != Draft && status != Pending);
	}

	/* When the post was last saved. Zeros in `post_modified_gmt` are those of a draft that was saved once: core REST then takes the site's clock too. */
	public static function modified(fields:NativeAssocArray<NativeValue>):PostDate {
		return moment(fields, "post_modified", true);
	}

	/* The date of a column: its UTC one or, for zeros there and with `local`, the one on the site's clock. */
	static function moment(fields:NativeAssocArray<NativeValue>, column:String, local:Bool):PostDate {
		final gmt = text(field(fields, column + "_gmt"));
		final zeros = gmt == NO_DATE;
		final site = zeros && local ? text(field(fields, column)) : NO_DATE;
		return PhpPostDates.stored(site != NO_DATE ? text(Native.get_gmt_from_date(site)) : zeros ? "" : gmt, "");
	}

	/* The property, or null when the post has no such property set. */
	public static function field(fields:NativeAssocArray<NativeValue>, name:String):Null<NativeValue> {
		return Native.array_key_exists(name, fields) ? fields[name] : null;
	}

	/* The type that `value` names, or null for any other. */
	public static function postType(value:NativeValue):Null<PostType> {
		return switch text(value) {
			case "post": PostType.Post;
			case "page": PostType.Page;
			case _: null;
		};
	}

	/* The status that `value` names, or null for text outside `PostStatus` or a value that is not text. */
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

	/* A whole number of a column, which WordPress gives as an int or, for the author, as its text; 0 for any other value. */
	public static function whole(value:Null<NativeValue>):Int {
		final given = value != null && (Native.is_int(value) || Native.is_string(value)) ? Native.intval(value) : 0;
		return given >= -INT_MAX - 1 && given <= INT_MAX ? given : 0;
	}

	/* The text, or `""` for a value that is not text. */
	public static function text(value:NativeValue):String {
		return Native.is_string(value) ? Native.strval(value) : "";
	}
}
#end
