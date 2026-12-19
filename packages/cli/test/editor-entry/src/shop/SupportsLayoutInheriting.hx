package shop;

import shop.editor.Rack;
import shop.editor.RackViews;
import wordpresshx.WordPress;

/** A constrained setting on a flow layout whose content width toggle is off. **/
final class SupportsLayoutInheriting {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				supports: {layout: {allowInheriting: false, allowJustification: false}},
				edit: RackViews.edit,
				save: RackViews.save
			})
		]
	});
}
