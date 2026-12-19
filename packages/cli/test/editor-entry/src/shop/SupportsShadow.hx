package shop;

import shop.editor.Rack;
import shop.editor.RackViews;
import wordpresshx.WordPress;

/** A support that WordPressHx does not type yet. **/
final class SupportsShadow {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				supports: {shadow: true},
				edit: RackViews.edit,
				save: RackViews.save
			})
		]
	});
}
