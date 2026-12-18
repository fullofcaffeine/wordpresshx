package shop;

import shop.editor.ForeignAliasViews;
import shop.editor.Rack;
import wordpresshx.WordPress;

/** A template that names another plugin's block through an import alias of `ForeignBlock`. **/
final class NestedForeignAlias {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				edit: ForeignAliasViews.edit,
				save: ForeignAliasViews.save
			})
		]
	});
}
