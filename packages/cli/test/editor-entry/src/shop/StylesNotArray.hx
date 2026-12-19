package shop;

import shop.editor.Rack;
import shop.editor.RackViews;
import wordpresshx.WordPress;

/** Styles that are not an array literal. **/
final class StylesNotArray {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				styles: "framed",
				edit: RackViews.edit,
				save: RackViews.save
			})
		]
	});
}
