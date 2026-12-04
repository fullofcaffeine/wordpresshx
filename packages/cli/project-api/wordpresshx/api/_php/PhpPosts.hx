package wordpresshx.api._php;

#if php
import php.NativeAssocArray;
import wordpresshx.api._php.Native;
import wordpresshx.api.Post;
import wordpresshx.api.PostStatus;
import wordpresshx.api.PostType;

/**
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
	- a title or slug that is not a string reads as `""`.
**/
final class PhpPosts {
	static inline final INT_MAX = 2147483647;

	public static function query(type:PostType, status:PostStatus, limit:Int):Array<Post> {
		final args = new NativeAssocArray<String>();
		args["post_type"] = type;
		args["post_status"] = status;
		args["numberposts"] = Std.string(limit);
		args["orderby"] = "date";
		args["order"] = "DESC";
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

	static function read(value:NativeValue):Null<Post> {
		final post = Std.downcast(value, WpPost);
		if (post == null || !Native.is_int(post.ID)) {
			return null;
		}
		final id = Native.intval(post.ID);
		final type = postType(post.post_type);
		final status = postStatus(post.post_status);
		if (id < 1 || id > INT_MAX || type == null || status == null) {
			return null;
		}
		if (status != PostStatus.Publish && !Native.current_user_can("read_post", id)) {
			return null;
		}
		return {
			id: id,
			type: type,
			status: status,
			title: text(post.post_title),
			slug: text(post.post_name)
		};
	}

	static function postType(value:NativeValue):Null<PostType> {
		return switch text(value) {
			case "post": PostType.Post;
			case "page": PostType.Page;
			case _: null;
		};
	}

	static function postStatus(value:NativeValue):Null<PostStatus> {
		return switch text(value) {
			case "publish": PostStatus.Publish;
			case "future": PostStatus.Future;
			case "draft": PostStatus.Draft;
			case "pending": PostStatus.Pending;
			case "private": PostStatus.Private;
			case _: null;
		};
	}

	static function text(value:NativeValue):String {
		return Native.is_string(value) ? Native.strval(value) : "";
	}
}
#end
