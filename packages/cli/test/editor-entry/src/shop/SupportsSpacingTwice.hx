package shop;

import shop.editor.Rack;
import shop.editor.RackViews;
import wordpresshx.WordPress;

/** A padding side named twice. **/
final class SupportsSpacingTwice {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				supports: {spacing: {padding: [Top, Top]}},
				edit: RackViews.edit,
				save: RackViews.save
			})
		]
	});
}
