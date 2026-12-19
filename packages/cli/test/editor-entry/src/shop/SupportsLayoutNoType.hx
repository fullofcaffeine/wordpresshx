package shop;

import shop.editor.Rack;
import shop.editor.RackViews;
import wordpresshx.WordPress;

/** A layout property without a layout type. **/
final class SupportsLayoutNoType {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				supports: {layout: {justifyContent: Center}},
				edit: RackViews.edit,
				save: RackViews.save
			})
		]
	});
}
