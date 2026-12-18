package shop;

import shop.editor.Rack;
import shop.editor.RackViews;
import wordpresshx.WordPress;

/** A justification that the vertical flex layout does not offer. **/
final class SupportsLayoutJustify {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				supports: {layout: {type: Flex, orientation: Vertical, justifyContent: SpaceBetween}},
				edit: RackViews.edit,
				save: RackViews.save
			})
		]
	});
}
