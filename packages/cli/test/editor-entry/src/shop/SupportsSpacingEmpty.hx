package shop;

import shop.editor.Rack;
import shop.editor.RackViews;
import wordpresshx.WordPress;

/** No margin side. **/
final class SupportsSpacingEmpty {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				supports: {spacing: {margin: []}},
				edit: RackViews.edit,
				save: RackViews.save
			})
		]
	});
}
