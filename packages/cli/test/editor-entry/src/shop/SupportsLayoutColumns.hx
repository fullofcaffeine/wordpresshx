package shop;

import shop.editor.Rack;
import shop.editor.RackViews;
import wordpresshx.WordPress;

/** A grid of no columns. **/
final class SupportsLayoutColumns {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				supports: {layout: {type: Grid, columnCount: 0}},
				edit: RackViews.edit,
				save: RackViews.save
			})
		]
	});
}
