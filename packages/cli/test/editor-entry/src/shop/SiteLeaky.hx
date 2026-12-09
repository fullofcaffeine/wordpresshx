package shop;

import shop.editor.Leaky;
import wordpresshx.WordPress;

/** An edit view that calls a markup function: the call types against the stub and the check after typing refuses it. */
final class SiteLeaky {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.dynamicBlock(Banner, {
				title: "Banner",
				category: Widgets,
				edit: Leaky.edit,
				render: shop.markup.BannerView.render
			})
		]
	});
}
