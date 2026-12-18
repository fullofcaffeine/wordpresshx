package shop;

import shop.editor.Rack;
import shop.editor.RackViews;
import wordpresshx.WordPress;

/** A name that is neither a block class of the plugin nor a WordPress block. **/
final class NestedNeither {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				allowedBlocks: [Paragraph, Paragrah],
				edit: RackViews.edit,
				save: RackViews.save
			})
		]
	});
}
