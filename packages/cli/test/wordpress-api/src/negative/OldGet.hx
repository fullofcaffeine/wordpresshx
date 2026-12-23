package negative;

import wordpresshx.api.Posts;

class OldGet {
	public static function title(id:Int):Bool {
		return Posts.get(id) == null;
	}
}
