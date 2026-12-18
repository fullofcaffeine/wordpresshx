package shop;

import shop.Banner;
import shop.Crate;
import shop.editor.BannerEditor;
import shop.editor.CrateEditor;
import shop.markup.BannerView;
import shop.markup.CrateView;
import wordpresshx.WordPress;

/** A dynamic block whose edit view shows inner blocks, while its render function takes no `BlockContent`. **/
final class NestedDynamic {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.dynamicBlock(Crate, {
				title: "Crate",
				category: Widgets,
				edit: CrateEditor.edit,
				render: CrateView.plain
			}),
			Blocks.dynamicBlock(Banner, {
				title: "Banner",
				category: Widgets,
				edit: BannerEditor.edit,
				render: BannerView.render
			})
		]
	});
}
