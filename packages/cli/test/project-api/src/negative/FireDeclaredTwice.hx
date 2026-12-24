package negative;

import wordpresshx.WordPress;

final class FireDeclaredTwice {
	static final sent:FilterHook<(count:Int) -> Int> = Hook.declareFilter("hook_tracer_sent");
	static final alsoSent:ActionHook<(name:String) -> Void> = Hook.declareAction("hook_tracer_sent");

	public static function send():Int {
		alsoSent.fire("Ada");
		return sent.apply(7);
	}
}
