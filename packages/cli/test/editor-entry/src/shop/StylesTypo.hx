package shop;

import shop.editor.Rack;
import shop.editor.RackViews;
import wordpresshx.WordPress;

/** A style with a misspelt key. **/
final class StylesTypo {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				styles: [{name: "framed", lable: "Framed"}],
				edit: RackViews.edit,
				save: RackViews.save
			})
		]
	});
}
