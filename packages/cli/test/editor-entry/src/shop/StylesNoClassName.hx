package shop;

import shop.editor.Rack;
import shop.editor.RackViews;
import wordpresshx.WordPress;

/** Styles on a block without the className attribute. **/
final class StylesNoClassName {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				supports: {customClassName: false},
				styles: [{name: "framed", label: "Framed"}],
				edit: RackViews.edit,
				save: RackViews.save
			})
		]
	});
}
