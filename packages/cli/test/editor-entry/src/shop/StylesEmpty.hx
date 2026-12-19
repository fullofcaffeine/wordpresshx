package shop;

import shop.editor.Rack;
import shop.editor.RackViews;
import wordpresshx.WordPress;

/** No style. **/
final class StylesEmpty {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				styles: [],
				edit: RackViews.edit,
				save: RackViews.save
			})
		]
	});
}
