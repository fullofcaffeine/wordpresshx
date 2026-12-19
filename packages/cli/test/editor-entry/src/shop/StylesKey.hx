package shop;

import shop.editor.Rack;
import shop.editor.RackViews;
import wordpresshx.WordPress;

/** A style with CSS of its own, as register_block_style takes it. **/
final class StylesKey {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				styles: [
					{name: "framed", label: "Framed", inlineStyle: ".is-style-framed { border: 1px solid; }"}
				],
				edit: RackViews.edit,
				save: RackViews.save
			})
		]
	});
}
