package wordpress.hx.gutenberg.block;

#if macro
import haxe.macro.Expr;
#end

/**
	A block's inner blocks: the blocks an author places inside it, as
	WordPress's `useInnerBlocksProps` shows and saves them.

	The edit view spreads `InnerBlocksProps.edit` on the element that holds
	the inner blocks, and the save view spreads `InnerBlocksProps.save` on
	the same element:

	```haxe
	public static function edit(props:EditProps<CardList>):BrowserNode {
		return <ul {...InnerBlocksProps.edit(props, BlockProps.edit({className: "card-list"}), {
			template: [Template.block(Card, {title: "First card"})],
			orientation: Horizontal
		})} />;
	}

	public static function save(props:SaveProps<CardList>):BrowserNode {
		return <ul {...InnerBlocksProps.save(props, BlockProps.save({className: "card-list"}))} />;
	}
	```

	The first argument is the view's own props: they tell the compiler which
	block holds the inner blocks, and are not passed on. The second is the
	element's props, normally `BlockProps.edit` or `BlockProps.save` when the
	block's own element holds the inner blocks, or `{className: ...}` for an
	element inside it. The call is WordPress's
	`useInnerBlocksProps(blockProps, options)` or
	`useInnerBlocksProps.save(blockProps)`, unchanged. On the block's own
	element, `{className: ...}` without `BlockProps.edit` compiles, but the
	editor then cannot select the block or apply its supports; no check
	catches that yet (`wordpresshx-dzc`).

	Which blocks may be placed inside is the block's `allowedBlocks`, and the
	`parent` and `ancestor` of the blocks placed, in its declaration; the
	inserter reads them from `block.json`. The options are:

	- `template`: the blocks the block holds when it is inserted (`Template`);
	- `templateLock`: what an author may change (`TemplateLock`); left out,
	  the lock of the block around it applies;
	- `orientation`: `Vertical` (WordPress's default) or `Horizontal`.

	A static block whose edit view shows inner blocks must save them with
	`InnerBlocksProps.save`. A dynamic block saves them by itself
	(`InnerBlocks.Content`), and its render function must take them as
	`BlockContent`.
**/
class InnerBlocksProps {
	/** The props of the element that shows the block's inner blocks in the editor. */
	public static macro function edit(props:Expr, blockProps:Expr, ?options:Expr):Expr {
		return wordpress.hx.gutenberg.block._internal.InnerBlocksBuilder.edit(props, blockProps, options);
	}

	/** The props of the element that holds the block's inner blocks in the saved HTML. */
	public static macro function save(props:Expr, blockProps:Expr):Expr {
		return wordpress.hx.gutenberg.block._internal.InnerBlocksBuilder.save(props, blockProps);
	}
}
