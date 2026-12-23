package acme.site.markup;

import wordpresshx.api.Posts;

/** A markup-package function that tries to read a post itself. */
final class LatestCard {
	public static function title(postId:Int):String {
		final post = Posts.find(Post, postId);
		return post == null ? "" : post.title;
	}
}
