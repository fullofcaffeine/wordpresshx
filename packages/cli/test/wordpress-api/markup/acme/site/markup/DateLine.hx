package acme.site.markup;

import wordpresshx.api.Post;

/** A date in a text: the visitor would see it in UTC. */
final class DateLine {
	public static function day(post:Post):String {
		return 'On ${post.date}.';
	}
}
