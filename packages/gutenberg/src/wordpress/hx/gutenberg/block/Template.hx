package wordpress.hx.gutenberg.block;

#if macro
import haxe.macro.Expr;
#end

/**
	The blocks that a block holds when it is inserted, written in the
	`template` of `InnerBlocksProps.edit`:

	```haxe
	InnerBlocksProps.edit(props, BlockProps.edit({}), {
		template: [
			Template.block(Card, {title: "First card"}),
			Template.block(Card, {title: "Second card"}, [Template.block(Paragraph)])
		]
	})
	```

	Each entry names a block of the plugin by its attributes class, or a
	WordPress block by its `CoreBlock` name; then, optionally, the attributes
	it starts with, each checked against the attributes class as
	`EditAttributes.set` checks them, and the blocks it holds. A WordPress
	block takes no attributes here.

	An entry without inner blocks leaves alone the blocks that its block
	holds; with a list, even an empty one, a template that applies again (a
	`templateLock` of `All` or `ContentOnly`) makes them that list.

	WordPress does not check a template against `allowedBlocks` and
	`parent`, but WordPressHx does: each entry must be a block that the
	editor lets an author insert where the template puts it.
**/
class Template {
	/** One block of a template; it is valid only in the `template` of `InnerBlocksProps.edit`. */
	public static macro function block(reference:Expr, ?attributes:Expr, ?children:Expr):Expr {
		return wordpress.hx.gutenberg.block._internal.InnerBlocksBuilder.entryOutsideTemplate(haxe.macro.Context.currentPos());
	}
}
