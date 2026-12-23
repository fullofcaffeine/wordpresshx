package acme.site;

import wordpresshx.api.PostOf;
import wordpresshx.api.Posts;

/** Ordinary plugin code outside the markup package: an action may write post meta. */
final class Finisher {
	public static function finish(task:PostOf<Task>):Bool {
		return Posts.update(task, {meta: {done: true}}).match(Updated(_));
	}
}
