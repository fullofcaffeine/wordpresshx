package wordpresshx.api;

/**
	What `Posts.update` did, for a `PostOf<Task>` or a `Post`. Only `Updated`
	says that every value given is stored, so a refusal cannot pass for a
	success:

	```haxe
	return switch Posts.update(form.task, {meta: {due: form.due}}) {
		case Updated(task): {type: Success, message: '${task.title} is due ${task.meta.due}.'};
		case Refused: {type: Error, message: "You may not change the due date."};
		case Failed: {type: Error, message: "WordPress did not store the due date."};
	}
	```
**/
enum PostUpdate<P> {
	/**
		Every value given is stored, also when it was stored before. `post` is
		the post read again after the write, without its content, so it has the
		title, slug and meta as they are stored, which can differ from the
		values given: WordPress or another plugin filters the title and the
		content, WordPress makes the slug unique when the post is published or
		private, and drops it when the post is `Pending` and the user may not
		publish (`Failed` when the call gave the slug), a meta field's
		sanitize method can change its value, and an `Int` that arithmetic
		took outside 32 bits is stored as the field's default, which WordPress
		reports with `_doing_it_wrong()`.
	**/
	Updated(post:P);

	/**
		Nothing was changed: the user may not edit the post, publish it, give
		it one of the terms or write one of the post meta fields given; there
		is no such term; the status is `Future`; or the post is gone, of
		another type, or has a status that is not in `PostStatus`, such as the
		trash or an auto-draft, or its post type is not registered (before
		`init`, or while the plugin is uninstalled).
	**/
	Refused;

	/**
		WordPress did not store every value: the database refused one,
		another plugin's filter stopped the write or gave the post another
		status, the post would have no title, content and excerpt, its date
		is still to come so that `Publish` left it scheduled, or other code
		removed the post meanwhile. The title, content, slug and status are
		written first, together, then the terms, then the meta fields in the
		order they are given. When one fails, the values before it are stored,
		and the terms or meta after it are not.
	**/
	Failed;
}
