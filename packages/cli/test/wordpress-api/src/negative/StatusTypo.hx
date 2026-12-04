package negative;

import wordpresshx.api.Post;

class StatusTypo {
	public static function isPublished(post:Post):Bool {
		return post.status == "publised";
	}
}
