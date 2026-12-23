package wordpresshx.api;

/**
	What `Posts.update` did, for a `PostOf<Task>` or a `Post`. Only `Updated`
	says that every value given is stored, so a refusal cannot pass for a
	success:

	```haxe
	return switch Posts.update(form.task, {meta: {due: form.due}}) {
		case Updated(task): {type: Success, message: '${task.title} is due ${task.meta.due}.'};
		case Refused(_): {type: Error, message: "You may not change the due date."};
		case Failed(_): {type: Error, message: "WordPress did not store the due date."};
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
		Nothing was changed. `reason` says why: the user may not change this
		post in this way, or there is no such post (`NotAllowed` for both), or
		a value given cannot be used, such as the slug of a term that does not
		exist (`NoSuchTerm`), or the post would have no text (`EmptyPost`). A post in the trash, an auto-draft and any other
		status that is not in `PostStatus` is no such post.
	**/
	Refused(reason:PostRefusal);

	/**
		WordPress did not store every value: the database refused one,
		another plugin's filter stopped the write or gave the post another
		status, its date is still to come so that `Publish` left it
		scheduled, or other code removed the post meanwhile. `failure.code`
		names the cause. The title, content, slug and status are
		written first, together, then the terms, then the meta fields in the
		order they are given. When one fails, the values before it are stored,
		and the terms or meta after it are not.
	**/
	Failed(failure:PostFailure);
}
