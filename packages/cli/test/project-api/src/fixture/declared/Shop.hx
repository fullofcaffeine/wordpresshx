package fixture.declared;

import wordpresshx.WordPress;

/** Contracts for hooks that wordpresshx.WordPress.Hooks does not review, and callbacks for them. */
final class Shop {
	/** WooCommerce fires `apply_filters( 'woocommerce_get_price_html', $price, $product )`; the contract stops before the product object. */
	public static final priceHtml:FilterHook<(html:String) -> String> = Hook.declareFilter("woocommerce_get_price_html");

	/** WooCommerce fires `do_action( 'woocommerce_payment_complete', $order_id, $transaction_id )`; the contract stops after the order ID. */
	public static final orderPaid:ActionHook<(orderId:Int) -> Void> = Hook.declareAction("woocommerce_payment_complete");

	/** The plugin's own filter: `apply_filters( 'hook_tracer_badge', $label, $count, $featured )`. */
	public static final badge:FilterHook<(label:String, count:Int, featured:Bool) -> String> = Hook.declareFilter("hook_tracer_badge");

	static var paidOrders = 0;

	public static function labelPrice(html:String):String {
		return html + " (" + paidOrders + " paid)";
	}

	public static function countPaid(orderId:Int):Void {
		if (orderId > 0) {
			paidOrders++;
		}
	}

	public static function fullBadge(label:String, count:Int, featured:Bool):String {
		return (featured ? "*" : "") + label + " x" + count;
	}

	public static function shortBadge(label:String):String {
		return "[" + label + "]";
	}
}
