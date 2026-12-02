package wordpress.hx.gutenberg.block;

#if macro
import haxe.macro.Expr;
#end

/** Compile-time entry point for static Gutenberg browser behavior. */
class StaticBlock {
	/**
	 * Declares one static block: its `block.json` metadata (`name`, `title`,
	 * `category`, and the other fields `Block.define` accepts, except `assets`),
	 * its `edit` and `save` views, and an optional ordered `deprecations` list.
	 * The compiler checks the attribute, edit, save, and deprecation contracts
	 * and emits the browser `registerBlockType` call. With
	 * `-D wordpress_hx_static_block_output=<directory>` it also writes
	 * `blocks/<slug>/block.json`, whose `editorScript` is the adjacent
	 * `editor.js` bundle.
	 */
	public static macro function register(attributeShape:Expr, options:Expr):Expr {
		return wordpress.hx.gutenberg.block._internal.StaticBlockBuilder.register(attributeShape, options);
	}

	/** Marker accepted only inside the literal `deprecations` array. */
	public static macro function deprecated(attributeShape:Expr, options:Expr):Expr {
		return macro @:pos(options.pos) null;

	}
}
