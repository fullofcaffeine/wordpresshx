package shop;

import shop.editor.Rack;
import shop.editor.RackViews;
import wordpresshx.WordPress;

/** A style whose name starts with default. **/
final class StylesDefaultPrefix {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				styles: [{name: "default-dark", label: "Dark"}],
				edit: RackViews.edit,
				save: RackViews.save
			})
		]
	});
}
