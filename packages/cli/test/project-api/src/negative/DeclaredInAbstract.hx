package negative;

import wordpresshx.WordPress;

/** Hook fields in an abstract, as `CoreHooks` holds its own. **/
abstract ShopHooks(Void) {
	public static final orderPaid:ActionHook<(orderId:Int) -> Void> = Hook.declareAction("woocommerce_payment_complete");
}

final class DeclaredInAbstract {
	public static final definition = WordPress.plugin({hooks: [Hook.action(ShopHooks.orderPaid, paid)]});

	public static function paid(orderId:Int, total:Int):Void {}
}
