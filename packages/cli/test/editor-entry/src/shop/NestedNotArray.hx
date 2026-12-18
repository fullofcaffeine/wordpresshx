package shop;

import shop.CoreDefaults;
import shop.editor.Rack;
import shop.editor.RackViews;
import wordpresshx.WordPress;

/** `allowedBlocks` that is not an array literal. **/
final class NestedNotArray {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				allowedBlocks: CoreDefaults.ALL,
				edit: RackViews.edit,
				save: RackViews.save
			})
		]
	});
}
