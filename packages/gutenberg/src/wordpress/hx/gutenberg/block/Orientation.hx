package wordpress.hx.gutenberg.block;

/**
	The direction of a block's inner blocks (`InnerBlocksProps.edit`'s
	`orientation`), as WordPress's `orientation` of `useInnerBlocksProps`:
	it turns the block movers and drag and drop to match. It does not lay
	the blocks out; the block's own markup and styles do.
**/
@:ts.type("'vertical' | 'horizontal'")
enum abstract Orientation(String) {
	var Vertical = "vertical";
	var Horizontal = "horizontal";
}
