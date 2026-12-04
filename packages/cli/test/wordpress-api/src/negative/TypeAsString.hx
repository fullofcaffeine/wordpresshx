package negative;

import wordpresshx.api.Posts;

class TypeAsString {
	public static function newest():Int {
		return Posts.query({type: "post"}).length;
	}
}
