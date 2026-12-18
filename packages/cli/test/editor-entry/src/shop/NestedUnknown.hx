package shop;

import shop.Product;
import shop.editor.Rack;
import shop.editor.RackViews;
import wordpresshx.WordPress;

/** A class that is not a block of the plugin: `Product` is a post type class. **/
final class NestedUnknown {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				allowedBlocks: [Paragraph, Product],
				edit: RackViews.edit,
				save: RackViews.save
			})
		]
	});
}
