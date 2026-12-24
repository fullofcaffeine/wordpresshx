package negative;

import wordpresshx.WordPress;

final class FireTooFewArguments {
	public static final badge:FilterHook<(label:String, count:Int) -> String> = Hook.declareFilter("hook_tracer_badge");

	public static function label():String {
		return badge.apply("New");
	}
}
