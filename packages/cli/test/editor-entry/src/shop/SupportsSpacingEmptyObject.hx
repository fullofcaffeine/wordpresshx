package shop;

import shop.editor.Rack;
import shop.editor.RackViews;
import wordpresshx.WordPress;

/** An empty spacing object. **/
final class SupportsSpacingEmptyObject {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				supports: {spacing: {}},
				edit: RackViews.edit,
				save: RackViews.save
			})
		]
	});
}
