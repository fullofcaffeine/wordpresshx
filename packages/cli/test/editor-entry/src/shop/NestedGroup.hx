package shop;

import shop.blocks.Group;
import shop.editor.CollisionViews;
import shop.editor.Rack;
import shop.editor.RackViews;
import wordpresshx.WordPress;

/** The plugin has a block whose class is `Group`, so a bare `Group` names two blocks. */
final class NestedGroup {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Group, {
				title: "Group",
				category: Text,
				edit: CollisionViews.editGroup,
				save: CollisionViews.saveGroup
			}),
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				allowedBlocks: [Paragraph, Group],
				edit: RackViews.edit,
				save: RackViews.save
			})
		]
	});
}
