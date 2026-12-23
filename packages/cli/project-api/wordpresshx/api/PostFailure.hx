package wordpresshx.api;

/**
	What stopped a write of `Posts` that is not complete.

	```haxe
	case Failed(failure): {type: Error, message: 'WordPress did not store it (${failure.code}).'};
	```

	A caller that does not care writes `Failed(_)`. A later version can add a
	field, which changes no code that reads this one.
**/
typedef PostFailure = {
	/**
		A short name for the cause, for a log or a message to somebody who
		looks after the site: it does not say what to do, and can name
		another plugin.

		It is the code of WordPress's own error, such as `db_update_error`
		when the database refused the post, or the code that another plugin's
		error has. When WordPress says nothing of its own, it is one of:

		- `wordpresshx_image`: the post does not have the featured image;
		- `wordpresshx_terms`: the post does not have all the terms;
		- `wordpresshx_meta`: a meta field does not hold the value, or another
		  plugin refused it for this very post;
		- `wordpresshx_changed`: the status, the slug or another field of the
		  post is not the one given, because of a filter; from
		  `Posts.restore`, a filter kept the post in the trash;
		- `wordpresshx_gone`: other code trashed or deleted the post
		  meanwhile, or gave it a status or type that `Posts` does not know;
		- `wordpresshx_unknown`: an error without a code.

		It is safe to print: whatever the error had, only lowercase letters,
		digits, `_` and `-` are left (`sanitize_key`). The error's message is
		left out, because it can hold HTML or a query of the database.
	**/
	final code:String;
}
