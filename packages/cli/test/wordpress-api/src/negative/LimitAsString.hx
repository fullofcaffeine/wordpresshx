package negative;

import wordpresshx.api.Posts;

class LimitAsString {
	public static function newest():Int {
		return Posts.query({limit: "5"}).length;
	}
}
