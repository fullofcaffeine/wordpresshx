package shop;

import shop.blocks.Quote;
import shop.editor.CollisionViews;
import shop.editor.Rack;
import shop.editor.RackViews;
import wordpresshx.WordPress;

/** The plugin has a block whose class is `Quote`, so a bare `Quote` names two blocks. */
final class NestedQuote {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Quote, {
				title: "Quote",
				category: Text,
				edit: CollisionViews.editQuote,
				save: CollisionViews.saveQuote
			}),
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				allowedBlocks: [Paragraph, Quote],
				edit: RackViews.edit,
				save: RackViews.save
			})
		]
	});
}
