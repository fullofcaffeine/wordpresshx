package shop;

import shop.markup.BannerView;
import wordpresshx.WordPress;

/** A markup function is server code: this compile sees it as a stub. */
final class SiteEditMarkup {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.dynamicBlock(Banner, {
				title: "Banner",
				category: Widgets,
				edit: BannerView.render,
				render: BannerView.render
			})
		]
	});
}
