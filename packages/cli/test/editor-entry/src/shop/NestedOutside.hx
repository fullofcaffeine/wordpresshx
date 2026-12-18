package shop;

import shop.editor.OutsideViews;
import shop.editor.Rack;
import wordpresshx.WordPress;

/** `Template.block` written outside a template. **/
final class NestedOutside {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				edit: OutsideViews.edit,
				save: OutsideViews.save
			})
		]
	});
}
