package shop;

import shop.editor.GenericViews;
import shop.editor.Rack;
import wordpresshx.WordPress;

/** Inner blocks in a helper whose props could be any block's. **/
final class NestedGeneric {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				edit: GenericViews.edit,
				save: GenericViews.save
			})
		]
	});
}
