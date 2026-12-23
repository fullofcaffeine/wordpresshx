package negative;

import wordpresshx.api.Posts;

class ListTotal {
	public static function pages():Int {
		return Posts.list(Post).total;
	}
}
