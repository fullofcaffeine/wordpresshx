package negative;

import wordpresshx.api.Posts;

class UnknownField {
	public static function newest():Int {
		return Posts.query({perPage: 5}).length;
	}
}
