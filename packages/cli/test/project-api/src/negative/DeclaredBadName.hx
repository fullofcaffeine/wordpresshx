package negative;

import wordpresshx.WordPress;

final class DeclaredBadName {
	public static final orderPaid:ActionHook<(orderId:Int) -> Void> = Hook.declareAction("Woo-Payment");

	public static final definition = WordPress.plugin({hooks: [Hook.action(orderPaid, countPaid)]});

	public static function countPaid(orderId:Int):Void {}
}
