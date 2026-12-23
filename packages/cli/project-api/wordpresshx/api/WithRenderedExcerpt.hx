package wordpresshx.api;

/**
	What `with: [RenderedExcerpt]` adds to a post. Write
	`Post & WithRenderedExcerpt` for a parameter that takes such a post.
**/
typedef WithRenderedExcerpt = {
	/**
		The excerpt as a theme prints it with `the_excerpt`, in a `<p>`: show
		it in a `<div>`. For a post without an excerpt of its own, WordPress
		renders the post's content and takes its first 55 words.

		It is null for a post whose password the visitor has not given, and
		inside the content of other posts in the cases in which
		`Posts.renderedContent` is null.
	**/
	final renderedExcerpt:Null<RenderedContent>;
}
