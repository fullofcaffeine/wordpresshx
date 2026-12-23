package wordpresshx.api;

/**
	What `Posts.create` did, for a `PostOf<Task>` or a `Post`:

	```haxe
	return switch Posts.create(Task, {title: form.title, meta: {due: form.due}}) {
		case Created(task): {type: Success, message: '${task.title} is on the board.'};
		case Refused: {type: Error, message: "You may not add this task."};
		case Failed(null): {type: Error, message: "The task could not be saved."};
		case Failed(task): {type: Error, message: '${task.title} was added without its date.'};
	}
	```
**/
enum PostCreate<P> {
	/** The post exists with every value given. `post` is the post as WordPress stored it, with its new `id`. */
	Created(post:P);

	/**
		Nothing was created: the user may not create such a post, publish it,
		give it one of the terms or write one of the post meta fields; there
		is no such term; the status is `Future`; or the post type is not
		registered (before `init`, or while the plugin is uninstalled).
	**/
	Refused;

	/**
		WordPress did not store everything. `post` is null when there is no
		new post, or other code trashed or deleted it at once. Otherwise the
		post exists, as `post` shows it, and a term, a meta value, the slug or
		the status is not the one given: creating it again would make a second
		post.
	**/
	Failed(post:Null<P>);
}
