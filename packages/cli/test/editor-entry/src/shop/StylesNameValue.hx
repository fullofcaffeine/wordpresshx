package shop;

import shop.editor.Rack;
import shop.editor.RackViews;
import wordpresshx.WordPress;

/** A style whose name is not a string literal. **/
final class StylesNameValue {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				styles: [{name: "fra" + "med", label: "Framed"}],
				edit: RackViews.edit,
				save: RackViews.save
			})
		]
	});
}
