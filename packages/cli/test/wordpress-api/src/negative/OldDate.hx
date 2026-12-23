package negative;

import wordpresshx.api.Post;

class OldDate {
	public static function text(post:Post):String {
		return post.dateGmt;
	}
}
