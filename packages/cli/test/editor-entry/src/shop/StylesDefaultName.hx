package shop;

import shop.editor.Rack;
import shop.editor.RackViews;
import wordpresshx.WordPress;

/** A style named default that is not the default style. **/
final class StylesDefaultName {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				styles: [{name: "default", label: "Standard"}, {name: "framed", label: "Framed"}],
				edit: RackViews.edit,
				save: RackViews.save
			})
		]
	});
}
