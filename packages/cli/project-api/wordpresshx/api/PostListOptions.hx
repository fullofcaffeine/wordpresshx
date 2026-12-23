package wordpresshx.api;

/**
	The options of `Posts.list` that every post type takes. Each is optional,
	and a null value is the same as leaving the option out. `Posts.list` also
	takes `term` and `meta`, which name a taxonomy class and a post meta field
	of the post type, so they are read where they are written.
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
		Words to look for, as WordPress's search reads them (`s`): each word
		in the title, the excerpt or the content, and a word that starts with
		`-` excludes the posts that have it. WordPress leaves
		password-protected posts out of a visitor's search.
	**/
	final ?search:String;
}
