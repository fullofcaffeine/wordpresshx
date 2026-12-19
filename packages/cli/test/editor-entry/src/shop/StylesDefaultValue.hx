package shop;

import shop.editor.Rack;
import shop.editor.RackViews;
import wordpresshx.WordPress;

/** A style whose isDefault is not true or false. **/
final class StylesDefaultValue {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				styles: [{name: "framed", label: "Framed", isDefault: 1}],
				edit: RackViews.edit,
				save: RackViews.save
			})
		]
	});
}
