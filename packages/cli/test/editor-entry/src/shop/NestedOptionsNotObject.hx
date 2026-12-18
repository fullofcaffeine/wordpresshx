package shop;

import shop.editor.OptionsVariableViews;
import shop.editor.Rack;
import wordpresshx.WordPress;

/** Options that are not written in the call. **/
final class NestedOptionsNotObject {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				edit: OptionsVariableViews.edit,
				save: OptionsVariableViews.save
			})
		]
	});
}
