package shop;

import shop.editor.Rack;
import shop.editor.RackViews;
import wordpresshx.WordPress;

/** A style named twice. **/
final class StylesTwice {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				styles: [
					{name: "framed", label: "Framed"},
					{name: "framed", label: "Framed again, with a thicker border"}
				],
				edit: RackViews.edit,
				save: RackViews.save
			})
		]
	});
}
