package shop;

import shop.editor.Rack;
import shop.editor.RackViews;
import wordpresshx.WordPress;

/** A style without a label. **/
final class StylesNoLabel {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				styles: [{name: "framed"}],
				edit: RackViews.edit,
				save: RackViews.save
			})
		]
	});
}
