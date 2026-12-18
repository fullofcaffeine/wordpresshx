package shop;

import shop.Crate;
import shop.editor.CrateEditor;
import shop.markup.BannerView;
import wordpresshx.WordPress;

/** A dynamic block whose edit view shows inner blocks, which its stored comment would lose. **/
final class NestedDynamic {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.dynamicBlock(Crate, {
				title: "Crate",
				category: Widgets,
				edit: CrateEditor.edit,
				render: BannerView.render
			})
		]
	});
}
