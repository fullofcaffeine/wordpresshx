package shop;

import shop.editor.Rack;
import shop.editor.RackViews;
import wordpresshx.WordPress;

/** An empty layout object. **/
final class SupportsLayoutEmpty {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				supports: {layout: {}},
				edit: RackViews.edit,
				save: RackViews.save
			})
		]
	});
}
