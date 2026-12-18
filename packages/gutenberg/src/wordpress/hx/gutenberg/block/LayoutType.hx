package wordpress.hx.gutenberg.block;

/**
	The layout type of a block that holds blocks (`supports.layout`'s
	`type`), as WordPress 7.0 lays out the inner blocks. Leaving `type` out
	is the flow layout, the blocks one below the other.

	```haxe
	supports: {layout: {type: Flex, flexWrap: NoWrap, justifyContent: Center}}
	```

	Write the name alone, as `Flex`; `WordPress.plugin` needs no import.
**/
enum abstract LayoutType(String) {
	var Flex = "flex";
	var Grid = "grid";
	var Constrained = "constrained";
}
