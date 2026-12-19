package shop;

import shop.editor.Rack;
import shop.editor.RackViews;
import wordpresshx.WordPress;

/** A style that is not an object literal. **/
final class StylesNotObject {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				styles: ["framed"],
				edit: RackViews.edit,
				save: RackViews.save
			})
		]
	});
}
