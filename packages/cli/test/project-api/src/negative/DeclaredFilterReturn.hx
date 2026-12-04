package negative;

import wordpresshx.WordPress;

final class DeclaredFilterReturn {
	public static final badge:FilterHook<(label:String, count:Int) -> Int> = Hook.declareFilter("hook_tracer_badge");

	public static final definition = WordPress.plugin({hooks: [Hook.filter(badge, NegativeTitles.decorate)]});
}
