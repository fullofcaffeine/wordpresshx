package shop;

import shop.editor.Rack;
import shop.editor.TemplateEntryViews;
import wordpresshx.WordPress;

/** A template entry that is not a `Template.block` call. **/
final class NestedTemplateEntry {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				edit: TemplateEntryViews.edit,
				save: TemplateEntryViews.save
			})
		]
	});
}
