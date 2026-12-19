package shop;

import shop.editor.Rack;
import shop.editor.RackViews;
import wordpresshx.WordPress;

/** Padding sides mixed with axes. **/
final class SupportsSpacingMixed {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				supports: {spacing: {padding: [Top, Vertical]}},
				edit: RackViews.edit,
				save: RackViews.save
			})
		]
	});
}
