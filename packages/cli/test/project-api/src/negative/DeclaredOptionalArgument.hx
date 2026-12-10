package negative;

import wordpresshx.WordPress;

final class DeclaredOptionalArgument {
	public static final orderPaid:ActionHook<(orderId:Int, ?paid:Bool) -> Void> = Hook.declareAction("woocommerce_payment_complete");
	public static final definition = WordPress.plugin({hooks: [Hook.action(orderPaid, countPaid)]});

	public static function countPaid(orderId:Int):Void {}
}
