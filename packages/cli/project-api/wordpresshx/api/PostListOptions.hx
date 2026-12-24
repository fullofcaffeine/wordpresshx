package wordpresshx.api;

/**
	The options of `Posts.list` that every post type takes. Each is optional,
	and a null value is the same as leaving the option out. `Posts.list` also
	takes `term` and `meta`, which name a taxonomy class and a post meta field
	of the post type, and `with`, a list of `PostPart`, so they are read where
	they are written.
**/
typedef PostListOptions = {
	/** The status; `PostStatus.Publish` when left out. */
	final ?status:PostStatus;

	/** How many posts a page holds, from 1 to `Posts.MAX_PER_PAGE` (100); 10 when left out. A smaller value reads 1 and a larger one 100. */
	final ?perPage:Int;

	/** Which page, from 1; 1 when left out, and for a smaller value. */
	final ?page:Int;

	/** What the posts are sorted by; `PostOrderBy.Date` when left out. */
	final ?orderBy:PostOrderBy;

	/** The direction; `SortOrder.Desc` when left out, as in WordPress. */
	final ?order:SortOrder;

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
