package negative;

import wordpresshx.WordPress;

final class FireNameIsPrefix {
	static final sent:ActionHook<(orderId:Int) -> Void> = Hook.declareAction("hook_tracer_");

	public static function send():Void {
		sent.fire(7);
	}
}
