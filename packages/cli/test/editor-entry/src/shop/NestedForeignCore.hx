package shop;

import shop.editor.Rack;
import shop.editor.RackViews;
import wordpresshx.WordPress;

/** WordPress's paragraph named as another plugin's block. **/
final class NestedForeignCore {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				allowedBlocks: [ForeignBlock.named("core/paragraph")],
				edit: RackViews.edit,
				save: RackViews.save
			})
		]
	});
}
