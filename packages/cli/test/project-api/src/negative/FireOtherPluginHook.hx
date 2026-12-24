package negative;

import wordpresshx.WordPress;

final class FireOtherPluginHook {
	public static final orderPaid:ActionHook<(orderId:Int) -> Void> = Hook.declareAction("woocommerce_payment_complete");

	public static function pay():Void {
		orderPaid.fire(7);
	}
}
