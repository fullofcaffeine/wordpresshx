package shop;

import shop.editor.Rack;
import shop.editor.StrayViews;
import wordpresshx.WordPress;

/** Inner blocks for the props of a class that is not a block of this plugin. **/
final class NestedNotBlock {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				edit: StrayViews.edit,
				save: StrayViews.save
			})
		]
	});
}
