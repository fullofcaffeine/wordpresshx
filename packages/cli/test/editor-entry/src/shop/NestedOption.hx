package shop;

import shop.editor.OptionViews;
import shop.editor.Rack;
import wordpresshx.WordPress;

/** An option that `InnerBlocksProps.edit` does not have. **/
final class NestedOption {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				edit: OptionViews.edit,
				save: OptionViews.save
			})
		]
	});
}
