package wordpress.hx.gutenberg.block;

#if macro
import haxe.macro.Expr;
#end

/**
	A block of another plugin, named in `parent`, `ancestor` or
	`allowedBlocks` of a block declaration:

	```haxe
	Blocks.staticBlock(Shelf, {title: "Shelf", category: Design,
		allowedBlocks: [Card, Paragraph, ForeignBlock.named("woocommerce/product-image")], ...})
	```

	The name is written as WordPress registers the block, `namespace/name`,
	and `block.json` gets it unchanged. The compiler checks only its form:
	whether the other plugin is installed, and registers that block, is known
	only on the site. A block of this plugin is named by its attributes class,
	and a block of WordPress by its `CoreBlock` value, so the name of a block
	that the plugin declares, or a name in `core/`, is a compile error.
	Another name in the plugin's namespace is valid, as one vendor's plugins
	often share one. A template holds only blocks of this plugin and of
	WordPress.

	Like `CoreBlock`, it needs no import in `WordPress.plugin`.
**/
class ForeignBlock {
	/** Another plugin's block, by its name; valid only in `parent`, `ancestor` and `allowedBlocks`. */
	public static macro function named(name:Expr):Expr {
		return wordpress.hx.gutenberg.block._internal.BlockReferences.foreignOutsideDeclaration(haxe.macro.Context.currentPos());
	}
}
