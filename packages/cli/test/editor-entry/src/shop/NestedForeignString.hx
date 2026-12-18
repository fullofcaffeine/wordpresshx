package shop;

import shop.editor.Rack;
import shop.editor.RackViews;
import wordpresshx.WordPress;

/** Another plugin's block named by string, as `main` accepted it. **/
final class NestedForeignString {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				allowedBlocks: [Paragraph, "woocommerce/product-image"],
				edit: RackViews.edit,
				save: RackViews.save
			})
		]
	});
}
