package shop;

import shop.editor.Rack;
import shop.editor.RackViews;
import wordpresshx.WordPress;

/** A constrained layout's property on a flex layout. **/
final class SupportsLayoutProperty {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				supports: {layout: {type: Flex, contentSize: "640px"}},
				edit: RackViews.edit,
				save: RackViews.save
			})
		]
	});
}
