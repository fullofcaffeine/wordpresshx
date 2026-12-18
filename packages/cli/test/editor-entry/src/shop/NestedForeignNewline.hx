package shop;

import shop.editor.Rack;
import shop.editor.RackViews;
import wordpresshx.WordPress;

/** Another plugin's block name with a line break at its end, which a pattern's `$` would let through. **/
final class NestedForeignNewline {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				allowedBlocks: [ForeignBlock.named("woocommerce/product-image\n")],
				edit: RackViews.edit,
				save: RackViews.save
			})
		]
	});
}
