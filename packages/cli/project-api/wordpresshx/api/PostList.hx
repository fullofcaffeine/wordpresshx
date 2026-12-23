package wordpresshx.api;

/**
	One page of posts that `Posts.listWithTotal` found, with the number of all the
	posts that match and of the pages they fill. A query that matches
	nothing gives `{posts: [], total: 0, pages: 0}`.
**/
typedef PostList<T> = {
	/** The posts of the page, in the query's order. */
	final posts:Array<T>;

	/**
		How many posts match on all the pages together: WordPress's
		`found_posts`. A page past the last one has no posts, and its `total`
		is still the number of matching posts, which WordPress counts again
		without the page, as the core REST API does.
	**/
	final total:Int;

	/**
		How many pages the matching posts fill: `total` divided by the page
		size WordPress used (`perPage`, unless a `pre_get_posts` action changed
		it), rounded up.
	**/
	final pages:Int;
}
