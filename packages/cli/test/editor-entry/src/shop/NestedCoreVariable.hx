package shop;

import shop.CoreDefaults;
import shop.editor.Rack;
import shop.editor.RackViews;
import wordpresshx.WordPress;

/** A `CoreBlock` read from a variable, whose value the compile does not know. **/
final class NestedCoreVariable {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				allowedBlocks: [Paragraph, CoreDefaults.current],
				edit: RackViews.edit,
				save: RackViews.save
			})
		]
	});
}
