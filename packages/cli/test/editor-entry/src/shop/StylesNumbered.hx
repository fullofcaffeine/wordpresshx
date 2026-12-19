package shop;

import shop.editor.Rack;
import shop.editor.RackViews;
import wordpresshx.WordPress;

/** A style whose name has two dashes before a number. **/
final class StylesNumbered {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				styles: [{name: "framed--2", label: "Framed"}],
				edit: RackViews.edit,
				save: RackViews.save
			})
		]
	});
}
