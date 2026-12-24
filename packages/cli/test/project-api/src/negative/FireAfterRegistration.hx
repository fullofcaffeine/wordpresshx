package negative;

import wordpresshx.WordPress;

final class FireAfterRegistration {
	static final sent:ActionHook<(orderId:Int) -> Void> = Hook.declareAction("hook_tracer_sent");
	static final alsoSent:ActionHook<(orderId:Int, paid:Bool) -> Void> = Hook.declareAction("hook_tracer_sent");

	public static final definition = WordPress.plugin({
		hooks: [Hook.action(sent, onSent)]
	});

	public static function onSent(orderId:Int):Void {
		alsoSent.fire(orderId, true);
	}
}
