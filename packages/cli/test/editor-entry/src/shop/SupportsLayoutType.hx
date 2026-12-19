package shop;

import shop.editor.Rack;
import shop.editor.RackViews;
import wordpresshx.WordPress;

/** A layout type that WordPress does not have. **/
final class SupportsLayoutType {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				supports: {layout: {type: Column}},
				edit: RackViews.edit,
				save: RackViews.save
			})
		]
	});
}
