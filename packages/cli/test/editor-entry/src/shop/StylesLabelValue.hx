package shop;

import shop.editor.Rack;
import shop.editor.RackViews;
import wordpresshx.WordPress;

/** A style whose label is translated with tr. **/
final class StylesLabelValue {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				styles: [{name: "framed", label: tr("Framed")}],
				edit: RackViews.edit,
				save: RackViews.save
			})
		]
	});
}
