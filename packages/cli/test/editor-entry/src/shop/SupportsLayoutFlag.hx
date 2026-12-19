package shop;

import shop.editor.Rack;
import shop.editor.RackViews;
import wordpresshx.WordPress;

/** A flex setting on a grid layout that cannot switch. **/
final class SupportsLayoutFlag {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				supports: {layout: {type: Grid, allowWrap: false}},
				edit: RackViews.edit,
				save: RackViews.save
			})
		]
	});
}
