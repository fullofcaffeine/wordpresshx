package corner.shop;

import wordpresshx.WordPress;

/** Functions of `corner-shop.php`. `wphx` checks that they exist (`externPhp`), not what they take and return. */
@:phpGlobal private extern class Native {
	static function corner_shop_price(product:String):Null<Int>;
	static function corner_shop_price_label(cents:Int):String;
}

/** The existing PHP, as the Haxe code sees it: all that the two share is in this file. */
final class CornerShop {
	/** `corner-shop.php`: `apply_filters( 'corner_shop_price', $cents, $product )` */
	public static final price:FilterHook<(cents:Int, product:String) -> Int> = Hook.declareFilter("corner_shop_price");

	/** The price of a product as the shop writes it, or null when the shop does not sell it. */
	public static function priceLabel(product:String):Null<String> {
		final cents = Native.corner_shop_price(product);
		return cents == null ? null : Native.corner_shop_price_label(cents);
	}
}
