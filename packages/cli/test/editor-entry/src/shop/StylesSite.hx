package shop;

import shop.editor.Rack;
import shop.editor.RackViews;
import wordpresshx.WordPress;

/** Block styles: a default style and another, each named as a CSS class fragment and labelled. **/
final class StylesSite {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				styles: [
					{name: "plain", label: "Plain", isDefault: true},
					{name: "framed_box-2", label: "Framed box"}
				],
				edit: RackViews.edit,
				save: RackViews.save
			})
		]
	});
}
