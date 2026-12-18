package shop;

import shop.blocks.Button;
import shop.editor.CollisionViews;
import shop.editor.Rack;
import shop.editor.RackViews;
import wordpresshx.WordPress;

/** The plugin has a block whose class is `Button`, so a bare `Button` names two blocks. */
final class NestedButton {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Button, {
				title: "Button",
				category: Text,
				edit: CollisionViews.editButton,
				save: CollisionViews.saveButton
			}),
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				allowedBlocks: [Paragraph, Button],
				edit: RackViews.edit,
				save: RackViews.save
			})
		]
	});
}
