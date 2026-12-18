package shop;

import shop.editor.Rack;
import shop.editor.RackViews;
import wordpresshx.WordPress;

/** An empty `parent`, which would let the block in nowhere. **/
final class NestedEmpty {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				parent: [],
				edit: RackViews.edit,
				save: RackViews.save
			})
		]
	});
}
