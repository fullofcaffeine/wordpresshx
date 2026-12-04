package negative;

import wordpresshx.WordPress;

final class DeclaredTooManyArguments {
	public static final badge:FilterHook<(label:String) -> String> = Hook.declareFilter("hook_tracer_badge");

	public static final definition = WordPress.plugin({hooks: [Hook.filter(badge, decorate)]});

	public static function decorate(label:String, count:Int):String {
		return label + count;
	}
}
