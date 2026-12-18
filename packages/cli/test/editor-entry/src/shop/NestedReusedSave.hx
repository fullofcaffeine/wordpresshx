package shop;

import shop.editor.EmptyOptionsViews;
import shop.editor.PlainRackViews;
import shop.editor.Rack;
import wordpresshx.WordPress;

/**
	A deprecation that changes only the attributes reuses the current save
	view, as WordPress allows: that view still saves the current form, so the
	inner blocks are saved. The edit view passes empty options.
**/
final class NestedReusedSave {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				edit: EmptyOptionsViews.edit,
				save: EmptyOptionsViews.save,
				deprecations: [
					Blocks.deprecated(Rack, {version: "1.0.0", save: EmptyOptionsViews.save, migrate: PlainRackViews.keep})
				]
			})
		]
	});
}
