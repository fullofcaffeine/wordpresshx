package shop;

import shop.editor.Rack;
import shop.editor.RackViews;
import wordpresshx.WordPress;

/** Two default styles. **/
final class StylesTwoDefaults {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				styles: [
					{name: "plain", label: "Plain", isDefault: true},
					{name: "boxed", label: "Boxed", isDefault: true}
				],
				edit: RackViews.edit,
				save: RackViews.save
			})
		]
	});
}
