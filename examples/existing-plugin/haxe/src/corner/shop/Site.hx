package corner.shop;

import corner.shop.editor.OfferListEditor;
import corner.shop.markup.OfferListMarkup;
import wordpresshx.WordPress;

/** The weekly offers: the part of the Corner Shop plugin that is written in Haxe. */
final class Site {
	public static final definition = WordPress.plugin({
		externPhp: ["../corner-shop/corner-shop.php"],
		postTypes: [
			PostTypes.of(Offer, {urlSlug: "offers", menuIcon: "tag", sanitize: {percent: Offers.sensiblePercent}})
		],
		hooks: [Hook.filter(CornerShop.price, Offers.reduce)],
		settings: [SettingsPage.of(OfferSettings)],
		blocks: [
			Blocks.dynamicBlock(OfferList, {
				title: "Weekly offers",
				category: Widgets,
				description: "The newest offers, each with its reduced price.",
				icon: "tag",
				edit: OfferListEditor.edit,
				load: Offers.newest,
				render: OfferListMarkup.render
			})
		],
		editor: [Editor.metaPanel(Offer, {title: "Offer"})]
	});
}
