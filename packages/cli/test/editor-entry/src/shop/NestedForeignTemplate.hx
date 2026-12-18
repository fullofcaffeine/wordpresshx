package shop;

import shop.editor.ForeignTemplateViews;
import shop.editor.Rack;
import wordpresshx.WordPress;

/** A template that names another plugin's block. **/
final class NestedForeignTemplate {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				edit: ForeignTemplateViews.edit,
				save: ForeignTemplateViews.save
			})
		]
	});
}
