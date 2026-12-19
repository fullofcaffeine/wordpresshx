package shop;

import shop.editor.Rack;
import shop.editor.RackViews;
import wordpresshx.WordPress;

/** A layout written in block.json's shape, with its type under `default`. **/
final class SupportsLayoutDefault {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				supports: {layout: {"default": {type: Flex}}},
				edit: RackViews.edit,
				save: RackViews.save
			})
		]
	});
}
