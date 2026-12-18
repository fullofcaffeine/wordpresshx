package shop;

import shop.editor.CoreAttributesViews;
import shop.editor.Rack;
import wordpresshx.WordPress;

/** A template that gives attributes to a WordPress block. **/
final class NestedCoreAttributes {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				edit: CoreAttributesViews.edit,
				save: CoreAttributesViews.save
			})
		]
	});
}
