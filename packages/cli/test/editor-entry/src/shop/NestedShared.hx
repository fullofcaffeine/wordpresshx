package shop;

import shop.editor.PlainRackViews;
import shop.editor.Rack;
import shop.editor.RackViews;
import wordpresshx.WordPress;

/** Inner blocks for the props of an attributes class that two blocks share. **/
final class NestedShared {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				edit: RackViews.edit,
				save: RackViews.save
			}),
			Blocks.staticBlock(Rack, {
				title: "Other rack",
				category: Design,
				name: "shop/other-rack",
				edit: PlainRackViews.edit,
				save: PlainRackViews.save
			})
		]
	});
}
