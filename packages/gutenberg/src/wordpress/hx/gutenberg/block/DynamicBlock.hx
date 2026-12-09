package wordpress.hx.gutenberg.block;

#if macro
import haxe.macro.Expr;
#end

/**
	Compile-time entry point for a dynamic block: the editor shows a Haxe
	`edit` view, and the front end shows HTML that a server function renders
	on every request. WordPress stores only the block's attributes.
**/
class DynamicBlock {
	/**
	 * Declares one dynamic block: its `block.json` metadata (the fields that
	 * `StaticBlock.register` accepts) and its `edit` view. There is no `save`
	 * view: WordPress stores only the attributes, and a server function
	 * renders the front end. In a WordPressHx plugin that function is the
	 * block's `render` in `WordPress.plugin`, which also writes this call.
	 *
	 * Every attribute is a `String`, `Int`, or `Bool` with a default, normally
	 * its field initializer, and no `@:wpSource`.
	 */
	public static macro function register(attributeShape:Expr, options:Expr):Expr {
		return wordpress.hx.gutenberg.block._internal.StaticBlockBuilder.registerDynamic(attributeShape, options);
	}
}
