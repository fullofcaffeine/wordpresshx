package shop;

import shop.editor.Rack;
import shop.editor.RackViews;
import wordpresshx.WordPress;

/** Styles that name a stylesheet. **/
final class StylesNotArray {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				styles: "assets/rack.css",
				edit: RackViews.edit,
				save: RackViews.save
			})
		]
	});
}
