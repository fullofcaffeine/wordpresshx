package negative;

import wordpresshx.WordPress;

final class DeclaredCallbackMismatch {
	public static final badge:FilterHook<(label:String, count:Int) -> String> = Hook.declareFilter("hook_tracer_badge");

	public static final definition = WordPress.plugin({hooks: [Hook.filter(badge, decorate)]});

	public static function decorate(label:String, count:String):String {
		return label + count;
	}
}
