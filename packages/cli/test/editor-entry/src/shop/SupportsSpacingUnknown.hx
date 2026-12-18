package shop;

import shop.editor.Rack;
import shop.editor.RackViews;
import wordpresshx.WordPress;

/** A spacing support that WordPress does not have. **/
final class SupportsSpacingUnknown {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				supports: {spacing: {background: true}},
				edit: RackViews.edit,
				save: RackViews.save
			})
		]
	});
}
