package shop;

import shop.editor.Rack;
import shop.editor.RackViews;
import wordpresshx.WordPress;

/** An empty `allowedBlocks`, which would let no block in. **/
final class NestedEmpty {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				allowedBlocks: [],
				edit: RackViews.edit,
				save: RackViews.save
			})
		]
	});
}
