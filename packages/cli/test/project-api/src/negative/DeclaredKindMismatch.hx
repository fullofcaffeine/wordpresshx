package negative;

import wordpresshx.WordPress;

final class DeclaredKindMismatch {
	public static final badge:FilterHook<(label:String) -> String> = Hook.declareAction("hook_tracer_badge");

	public static final definition = WordPress.plugin({hooks: [Hook.filter(badge, NegativeTitles.decorate)]});
}
