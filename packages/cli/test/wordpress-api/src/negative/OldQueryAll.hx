package negative;

import wordpresshx.api.Posts;

class OldQueryAll {
	public static function count():Int {
		return Posts.query().length;
	}
}
