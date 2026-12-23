package acme.site.markup;

import acme.site.Task;
import wordpresshx.api.PostOf;
import wordpresshx.api.Posts;

/** A markup-package function that tries to write post meta itself. */
final class SaveTask {
	public static function finish(task:PostOf<Task>):Bool {
		return Posts.update(task, {meta: {done: true}}).match(Updated(_));
	}
}
