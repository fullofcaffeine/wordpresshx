package negative;

import wordpresshx.WordPress;

final class DeclaredActionReturn {
	public static final orderPaid:ActionHook<(orderId:Int) -> Bool> = Hook.declareAction("woocommerce_payment_complete");

	public static final definition = WordPress.plugin({hooks: [Hook.action(orderPaid, countPaid)]});

	public static function countPaid(orderId:Int):Void {}
}
