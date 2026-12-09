package shop;

import shop.server.Orders;
import wordpresshx.WordPress;

/** An edit view must be browser code in the editor package. */
final class SiteEditOutside {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.dynamicBlock(Banner, {
				title: "Banner",
				category: Widgets,
				edit: Orders.count,
				render: shop.markup.BannerView.render
			})
		]
	});
}
