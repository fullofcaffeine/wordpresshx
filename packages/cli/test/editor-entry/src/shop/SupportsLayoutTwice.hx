package shop;

import shop.editor.Rack;
import shop.editor.RackViews;
import wordpresshx.WordPress;

/** A layout property written twice. **/
final class SupportsLayoutTwice {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				supports: {layout: {type: Flex, flexWrap: NoWrap, flexWrap: Wrap}},
				edit: RackViews.edit,
				save: RackViews.save
			})
		]
	});
}
