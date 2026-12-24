package negative;

import wordpresshx.WordPress;

/** Compiled with the null safety of a project (FIXTURE_DEFINES). */
final class FireNullArgument {
	public static final sent:ActionHook<(orderId:Int) -> Void> = Hook.declareAction("hook_tracer_sent");

	public static function send(text:String):Void {
		sent.fire(Std.parseInt(text));
	}
}
