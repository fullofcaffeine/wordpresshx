package shop;

import shop.editor.Rack;
import shop.editor.UnsavedViews;
import wordpresshx.WordPress;

/** A block whose edit view shows inner blocks that its save view does not write. **/
final class NestedUnsaved {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				edit: UnsavedViews.edit,
				save: UnsavedViews.save
			})
		]
	});
}
