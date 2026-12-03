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
	 * `StaticBlock.register` accepts), its `edit` view, and `render`, the full
	 * path of the server function that renders it, such as
	 * `typed.news.markup.CardView.render`. There is no `save` view.
	 *
	 * Every attribute is a `String`, `Int`, or `Bool` with a default, normally
	 * its field initializer, and no `@:wpSource`. The render function takes one
	 * parameter per attribute, with the same name and type, in the order the
	 * attribute class declares them. The compiler that builds the server
	 * package checks that function; this browser compile only names it, so the
	 * editor entry must not import it. The build sets
	 * `-D wordpress_hx_block_render_package=<package>`, the one package a
	 * render function may live in.
	 */
	public static macro function register(attributeShape:Expr, options:Expr):Expr {
		return wordpress.hx.gutenberg.block._internal.StaticBlockBuilder.registerDynamic(attributeShape, options);
	}
}
