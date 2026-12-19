package shop;

import shop.editor.Rack;
import shop.editor.RackViews;
import wordpresshx.WordPress;

/** A style whose label is only a space. **/
final class StylesBlankLabel {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				styles: [{name: "framed", label: " "}],
				edit: RackViews.edit,
				save: RackViews.save
			})
		]
	});
}
