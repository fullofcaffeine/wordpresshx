package shop;

import shop.editor.Rack;
import shop.editor.RackViews;
import wordpresshx.WordPress;

/** Another plugin's block named in a form that WordPress refuses: capitals. **/
final class NestedForeignFormat {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				allowedBlocks: [ForeignBlock.named("WooCommerce/product-image")],
				edit: RackViews.edit,
				save: RackViews.save
			})
		]
	});
}
