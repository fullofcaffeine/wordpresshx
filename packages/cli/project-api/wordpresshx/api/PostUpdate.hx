package wordpresshx.api;

/**
	What `Posts.update` did. Only `Updated` says that every value given is
	stored, so a refusal cannot pass for a success:

	```haxe
	return switch Posts.update(form.task, {due: form.due}) {
		case Updated(task): {type: Success, message: '${task.title} is due ${task.meta.due}.'};
		case Refused: {type: Error, message: "You may not change the due date."};
		case Failed: {type: Error, message: "WordPress did not store the due date."};
	}
	```
**/
enum PostUpdate<T> {
	/**
		Every value given is stored, also when it was stored before. `post` is
		the post read again after the write, so `post.meta` has each value as
		it is stored, which can differ from the value given: the field's
		sanitize method can change it, and an `Int` that arithmetic took
		outside 32 bits is stored as the field's default, which WordPress
		reports with `_doing_it_wrong()`.
	**/
	Updated(post:PostOf<T>);

	/**
		Nothing was changed: the user may not edit the post or may not write
		one of the fields given, or the post is gone, of another type, or has a
		status that is not in `PostStatus`, such as the trash or an auto-draft, or its post type is not registered (before `init`, or
		while the plugin is uninstalled).
	**/
	Refused;

	/**
		WordPress did not store a value: the database refused it, another
		plugin's filter stopped the write, or other code removed the post
		during it. The fields are written in the order
		they are given, so those before it are stored and those after it are
		not.
	**/
	Failed;
}
