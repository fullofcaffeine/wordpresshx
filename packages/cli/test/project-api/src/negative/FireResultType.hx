package negative;

import wordpresshx.WordPress;

final class FireResultType {
	public static final badge:FilterHook<(label:String, count:Int) -> String> = Hook.declareFilter("hook_tracer_badge");

	public static function count():Int {
		return badge.apply("New", 3);
	}
}
