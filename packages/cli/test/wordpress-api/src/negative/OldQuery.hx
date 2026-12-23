package negative;

import wordpresshx.api.Posts;

class OldQuery {
	public static function count():Int {
		return Posts.query({type: Page, status: Draft, limit: 2 * 3}).length;
	}
}
