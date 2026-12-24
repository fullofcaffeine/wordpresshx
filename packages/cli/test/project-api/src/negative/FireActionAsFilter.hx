package negative;

import wordpresshx.WordPress;

final class FireActionAsFilter {
	public static final sent:ActionHook<(orderId:Int) -> Void> = Hook.declareAction("hook_tracer_sent");

	public static function send():Void {
		sent.apply(7);
	}
}
