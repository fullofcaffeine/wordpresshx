package shop;

import shop.blocks.List;
import shop.editor.CollisionViews;
import shop.editor.Rack;
import shop.editor.RackViews;
import wordpresshx.WordPress;

/** The plugin has a block whose class is `List`, so a bare `List` names two blocks. */
final class NestedList {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(List, {
				title: "List",
				category: Text,
				edit: CollisionViews.editList,
				save: CollisionViews.saveList
			}),
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				allowedBlocks: [Paragraph, List],
				edit: RackViews.edit,
				save: RackViews.save
			})
		]
	});
}
