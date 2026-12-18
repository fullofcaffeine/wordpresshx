package shop;

import shop.editor.Rack;
import shop.editor.RackViews;
import wordpresshx.WordPress;

/** A justification that the constrained layout does not offer. **/
final class SupportsLayoutConstrainedJustify {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				supports: {layout: {type: Constrained, justifyContent: Stretch}},
				edit: RackViews.edit,
				save: RackViews.save
			})
		]
	});
}
