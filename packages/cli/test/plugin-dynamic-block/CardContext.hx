package typed.cards;

/**
	The block context that the card's render function receives: each field
	is a context value that WordPress gives the block, by its name, and its
	initializer the value the render function receives when WordPress gives
	none. `render_block()` gives `postId` and `postType` of the post being
	shown, the Post Template block of a Query Loop gives those of each post
	it lists, and the Query Loop block gives its own blocks its `queryId`.
	wphx lists the names in `block.json` as `usesContext`.
**/
@:structInit final class CardContext {
	public final postId = 0;
	public final postType = "";
	public final queryId = 0;
}
