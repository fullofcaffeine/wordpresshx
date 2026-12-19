package shop;

import shop.editor.Rack;
import shop.editor.RackViews;
import wordpresshx.WordPress;

/** A style whose name ends with a dash. **/
final class StylesTrailingDash {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				styles: [{name: "framed-", label: "Framed"}],
				edit: RackViews.edit,
				save: RackViews.save
			})
		]
	});
}
