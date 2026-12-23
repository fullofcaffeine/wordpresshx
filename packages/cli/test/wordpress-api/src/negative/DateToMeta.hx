package negative;

import wordpresshx.api.Post;

class DateToMeta {
	public static function text(post:Post):String {
		return post.date;
	}
}
