package wordpress.hx.gutenberg.block;

/**
	A block of WordPress itself, where a block may be named: in `parent`,
	`ancestor` and `allowedBlocks` of a block declaration, and in
	`Template.block`. Write the name alone, as `Paragraph`, or as
	`CoreBlock.Paragraph`; neither needs an import in `WordPress.plugin`.

	```haxe
	Blocks.staticBlock(Shelf, {title: "Shelf", category: Design, allowedBlocks: [Card, Paragraph], ...})
	```

	There is one value for each block that WordPress registers from a
	`block.json` in the profile: for `wp70-release`, each `block.json` below
	`src/wp-includes/blocks` at the WordPress 7.0 tag, as
	`profile/wp70-release.core-blocks.json` lists them with each file's Git
	blob. WordPress 7.0 also registers the legacy `core/post-comments` from
	PHP, hidden from the inserter; it has no value. The value's name is the
	block name after `core/` in PascalCase: `core/list-item` is `ListItem`.

	A plugin block whose attributes class has the same simple name, such as a
	class `Quote`, makes the bare name ambiguous: write `CoreBlock.Quote` for
	WordPress's block, or the class with its package for the plugin's.
**/
@:build(wordpress.hx.gutenberg.block._internal.CoreBlockBuilder.build())
enum abstract CoreBlock(String) {}
