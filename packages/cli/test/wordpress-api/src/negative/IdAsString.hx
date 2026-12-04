package negative;

import wordpresshx.api.Posts;

class IdAsString {
	public static function title():String {
		final post = Posts.get("7");
		return post == null ? "" : post.title;
	}
}
