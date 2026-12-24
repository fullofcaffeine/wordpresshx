package negative;

import wordpresshx.WordPress;

final class FireLocalVariable {
	public static final badge:FilterHook<(label:String, count:Int) -> String> = Hook.declareFilter("hook_tracer_badge");

	public static function label(featured:Bool):String {
		final hook = badge;
		return hook.apply("New", 3);
	}
}
