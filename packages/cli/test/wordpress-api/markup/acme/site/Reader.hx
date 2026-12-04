package acme.site;

import wordpresshx.api.Posts;

/** Ordinary plugin code outside the markup package: a route handler may read posts. */
final class Reader {
	public static function title(postId:Int):String {
		final post = Posts.get(postId);
		return post == null ? "" : post.title;
	}
}
