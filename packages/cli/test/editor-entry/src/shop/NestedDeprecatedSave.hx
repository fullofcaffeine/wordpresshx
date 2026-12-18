package shop;

import shop.editor.PlainRackViews;
import shop.editor.Rack;
import shop.editor.RackViews;
import wordpresshx.WordPress;

/** A block whose earlier saved form writes inner blocks and whose current one does not. **/
final class NestedDeprecatedSave {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				edit: RackViews.edit,
				save: PlainRackViews.save,
				deprecations: [
					Blocks.deprecated(Rack, {version: "1.0.0", save: RackViews.save, migrate: PlainRackViews.keep})
				]
			})
		]
	});
}
