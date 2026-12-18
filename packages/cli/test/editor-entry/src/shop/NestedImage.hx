package shop;

import shop.blocks.Image;
import shop.editor.CollisionViews;
import shop.editor.Rack;
import shop.editor.RackViews;
import wordpresshx.WordPress;

/** The plugin has a block whose class is `Image`, so a bare `Image` names two blocks. */
final class NestedImage {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Image, {
				title: "Image",
				category: Text,
				edit: CollisionViews.editImage,
				save: CollisionViews.saveImage
			}),
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				allowedBlocks: [Paragraph, Image],
				edit: RackViews.edit,
				save: RackViews.save
			})
		]
	});
}
