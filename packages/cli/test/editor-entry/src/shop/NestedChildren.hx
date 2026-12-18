package shop;

import shop.editor.ChildrenViews;
import shop.editor.Rack;
import wordpresshx.WordPress;

/** An element that takes its children from the inner blocks and has children of its own. **/
final class NestedChildren {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				edit: ChildrenViews.edit,
				save: ChildrenViews.save
			})
		]
	});
}
