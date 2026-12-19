package shop;

import shop.editor.Rack;
import shop.editor.RackViews;
import wordpresshx.WordPress;

/** A style whose name is not a CSS class fragment. **/
final class StylesName {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				styles: [{name: "Framed box", label: "Framed box"}],
				edit: RackViews.edit,
				save: RackViews.save
			})
		]
	});
}
