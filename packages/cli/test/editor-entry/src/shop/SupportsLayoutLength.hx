package shop;

import shop.editor.Rack;
import shop.editor.RackViews;
import wordpresshx.WordPress;

/** A minimum column width without a unit. **/
final class SupportsLayoutLength {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				supports: {layout: {type: Grid, minimumColumnWidth: "12"}},
				edit: RackViews.edit,
				save: RackViews.save
			})
		]
	});
}
