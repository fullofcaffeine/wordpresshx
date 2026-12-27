package corner.shop;

import wordpresshx.api.*;

final class Offers {
	/** `corner_shop_price`: a product on offer costs less, wherever the shop shows its price. */
	public static function reduce(cents:Int, product:String):Int {
		final offers = Posts.list(Offer, {perPage: 1, meta: {product: product}});
		return offers.length == 0 ? cents : reduced(cents, offers[0].meta.percent);
	}

	/** The newest offers of products that the shop sells. */
	public static function newest(block:OfferList):Array<OfferRow> {
		final rows:Array<OfferRow> = [];
		for (offer in Posts.list(Offer, {perPage: block.count})) {
			final price = CornerShop.priceLabel(offer.meta.product);
			if (price != null) {
				rows.push({title: offer.title, price: (price : String)});
			}
		}
		return rows;
	}

	/** `percent` off, in whole cents. */
	public static function reduced(cents:Int, percent:Int):Int {
		return cents - Std.int(cents * percent / 100);
	}

	/** From 0 to 90 percent, wherever the field is saved from. */
	public static function sensiblePercent(value:Int):Int {
		return value < 0 ? 0 : value > 90 ? 90 : value;
	}
}
