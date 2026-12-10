package negative;

import wordpresshx.WordPress;

final class DeclaredFilterWithoutValue {
	public static final badge:FilterHook<() -> String> = Hook.declareFilter("hook_tracer_badge");
	public static final definition = WordPress.plugin({hooks: [Hook.filter(badge, NegativeTitles.decorate)]});
}
