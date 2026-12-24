package wordpresshx.api;

/**
	The options of `Posts.list` and `Posts.listAll` that every post type takes; `Posts.listAll` has no `perPage` and no `page`. Each is optional,
	and a null value is the same as leaving the option out. `Posts.list` also
	takes `term` and `meta`, which name a taxonomy class and a post meta field
	of the post type, and `with`, a list of `PostPart`, so they are read where
	they are written.
**/
typedef PostListOptions = {
	/**
		The status, or several: `[Draft, Pending]`. `PostStatus.Publish` when left out. Of each status, the list holds the
		posts that the user may read.
	**/
	final ?status:PostStatus;

	/**
		How many posts a page holds, from 1 to `Posts.MAX_PER_PAGE` (100); 10 when left out. A smaller value reads 1 and a
		larger one 100. A call with `ids` and neither `perPage` nor `page` gives all of them.
	**/
	final ?perPage:Int;

	/** Which page, from 1; 1 when left out, and for a smaller value. */
	final ?page:Int;

	/** What the posts are sorted by; when left out, the order of `ids`, or `PostOrderBy.Date` without `ids`. */
	final ?orderBy:PostOrderBy;

	/** The direction; `SortOrder.Desc` when left out, as in WordPress. It has no effect on `ids` whose `orderBy` is null: they keep their order. */
	final ?order:SortOrder;

	/**
		Only the posts with these IDs, in this order: `[for (id in related.split(",")) Std.parseInt(id) ?? 0]`. An ID that
		is no post of this type and status, or that the user may not read, is left out, and one that is there twice counts
		once. An empty list finds no post. A list that can be null is a compile error.
	**/
	final ?ids:Array<Int>;

	/** Not the posts with these IDs, such as `[post.id]`; also with `ids`. An empty list leaves nothing out. A list that can be null is a compile error. */
	final ?exclude:Array<Int>;

	/**
		The ID of the author. For 0, such as the ID of a visitor who is not
		logged in, the list is empty. An ID that can be null, as in an
		optional field of a query, is a compile error: test it first.
	**/
	final ?author:Int;

	/**
		The ID of the post above, such as `task.id` for the posts right below
		it; 0 for the posts at the top. An ID that can be null is a compile
		error, as for `author`. Only for `Page` and a post type with
		`hierarchical: true`.
	**/
	final ?parent:Int;

	/**
		Words to look for, as WordPress's search reads them (`s`): each word
		in the title, the excerpt or the content, and a word that starts with
		`-` excludes the posts that have it. WordPress leaves
		password-protected posts out of a visitor's search.
	**/
	final ?search:String;
}
