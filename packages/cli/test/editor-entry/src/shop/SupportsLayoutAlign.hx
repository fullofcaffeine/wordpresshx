package shop;

import shop.editor.Rack;
import shop.editor.RackViews;
import wordpresshx.WordPress;

/** A vertical alignment that the horizontal flex layout does not offer. **/
final class SupportsLayoutAlign {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				supports: {layout: {type: Flex, verticalAlignment: SpaceBetween}},
				edit: RackViews.edit,
				save: RackViews.save
			})
		]
	});
}
