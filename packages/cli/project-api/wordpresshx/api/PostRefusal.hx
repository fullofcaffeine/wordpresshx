package wordpresshx.api;

/**
	Why `Posts` refused a write. Nothing was changed.

	```haxe
	case Refused(NoSuchTerm(slug)): {type: Error, message: 'There is no topic "$slug".'};
	case Refused(_): {type: Error, message: "You may not add a task."};
	```

	A caller that does not care writes `Refused(_)`. A `switch` that names
	every reason, without `_`, is a compile error when a later version adds
	one.

	**No reason tells a visitor which posts exist.** A write that asks for
	the user's permission asks it first, and answers `NotAllowed` for a post
	that is not there and for one that the user may not change. The other
	reasons are only for a user who may make the write itself.
	The one text in a reason, a term's slug, holds no HTML.
**/
enum PostRefusal {
	/**
		The current user may not do this: change or create the post, publish
		it, set one of the terms, or write one of the fields. Also when there
		is no such post, or it is in the trash or of another type; the two are
		not told apart on purpose. Never from a `...WithoutPermissionCheck`.
	**/
	NotAllowed;

	/** The post is gone, in the trash or of another type. Only from a `...WithoutPermissionCheck`. */
	NoSuchPost;

	/**
		The taxonomy has no term with this slug, and none is created. `slug` is
		the one given, as WordPress looked it up (`sanitize_title`): lowercase
		letters, digits, `-`, `_` and `%`. It is `""` for an empty one.
	**/
	NoSuchTerm(slug:String);

	/**
		The status is one that no `PostStatus` names, as decoded JSON can hold. From `Posts.restore`: the post is not
		in the trash.
	**/
	WrongStatus;

	/**
		The text of the `date` is no date and time, or the status is `Future`
		without a `date`. Or the date and the status
		do not agree: WordPress would publish a `Future` post whose date is not
		ahead, and schedule a `Publish` one whose date is
		(`PostDate.isFuture`), also when that is the date that the post has
		already and the write gives none.
	**/
	WrongDate;

	/** There is no user with the ID given as `author` or, where the user's permission is asked, one who may not edit posts of this type. */
	WrongAuthor;

	/**
		The `parent` is not a post of the same type that the user may read, or
		it is the post itself or one below it. Also for any `parent` on a post
		type that is not hierarchical, such as a blog post.
	**/
	WrongParent;

	/**
		The `featuredImage` is not an image in the media library that the user
		may read, or the post type has no featured image.
	**/
	WrongImage;

	/** `Posts.trash` on a site without a trash (`EMPTY_TRASH_DAYS` is 0), where WordPress would delete the post for good. */
	NoTrash;

	/**
		The post type or the taxonomy is not registered: the code runs before
		`init`, or other code unregistered it. Also for terms of a taxonomy
		that posts of this type do not have, such as a page's.
	**/
	NotRegistered;
}
