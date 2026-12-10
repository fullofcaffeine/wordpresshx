package negative;

import wordpresshx.WordPress;

final class DeclaredNameNotLiteral {
	static inline final NAME = "hook_tracer_badge";

	public static final badge:FilterHook<(label:String) -> String> = Hook.declareFilter(NAME);
	public static final definition = WordPress.plugin({hooks: [Hook.filter(badge, NegativeTitles.decorate)]});
}
