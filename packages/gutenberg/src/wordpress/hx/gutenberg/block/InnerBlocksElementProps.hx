package wordpress.hx.gutenberg.block;

import wordpress.hx.gutenberg.browser.BrowserNode;

/**
	What `InnerBlocksProps.edit` and `InnerBlocksProps.save` return: the
	props of the element that holds a block's inner blocks, with the inner
	blocks as its children. Spread them on that element, and give it no
	children of its own:

	```haxe
	<ul {...InnerBlocksProps.save(props, BlockProps.save({className: "card-list"}))} />
	```

	WordPress's object also carries what `useBlockProps` gave it, such as the
	block's `ref`, and the spread passes all of it on.
**/
typedef InnerBlocksElementProps = {
	@:ts.optional
	@:optional final className:String;
	final children:BrowserNode;
}
