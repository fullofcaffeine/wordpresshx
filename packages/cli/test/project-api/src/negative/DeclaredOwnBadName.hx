package negative;

import wordpresshx.WordPress;

final class DeclaredOwnBadName {
	public static final shipped:ActionHook<(orderId:Int) -> Void> = Hook.declareAction("Hook_Tracer_Shipped=now");
}
