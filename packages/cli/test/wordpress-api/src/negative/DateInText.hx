package negative;

import wordpresshx.api.Post;

class DateInText {
	public static function text(post:Post):String {
		return 'On ${post.date}, at ${post.id}.';
	}
}
