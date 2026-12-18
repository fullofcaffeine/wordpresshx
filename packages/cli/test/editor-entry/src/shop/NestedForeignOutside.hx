package shop;

import shop.editor.ForeignOutsideViews;
import shop.editor.Rack;
import wordpresshx.WordPress;

/** `ForeignBlock.named` in a view, outside block metadata. **/
final class NestedForeignOutside {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				edit: ForeignOutsideViews.edit,
				save: ForeignOutsideViews.save
			})
		]
	});
}
