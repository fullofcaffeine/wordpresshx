package negative;

import wordpresshx.api.*;

class OldQueryValue {
	public static function count():Int {
		final query = {type: PostType.Page, limit: 5};
		return Posts.query(query).length;
	}
}
