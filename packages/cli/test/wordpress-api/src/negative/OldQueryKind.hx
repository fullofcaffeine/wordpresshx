package negative;

import wordpresshx.api.*;

class OldQueryKind {
	public static function count(kind:PostType):Int {
		return Posts.query({type: kind, limit: 5}).length;
	}
}
