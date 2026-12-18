package shop;

import shop.editor.Rack;
import shop.editor.TemplateVariableViews;
import wordpresshx.WordPress;

/** A template that is not written in the call. **/
final class NestedTemplateNotArray {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				edit: TemplateVariableViews.edit,
				save: TemplateVariableViews.save
			})
		]
	});
}
