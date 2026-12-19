package shop;

import shop.editor.Rack;
import shop.editor.RackViews;
import wordpresshx.WordPress;

/** A style whose label holds a line break. **/
final class StylesLabelControl {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				styles: [{name: "framed", label: "Framed\n"}],
				edit: RackViews.edit,
				save: RackViews.save
			})
		]
	});
}
