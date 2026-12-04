package negative;

import wordpresshx.WordPress;

final class DeclaredUnnamedArgument {
	public static final badge:FilterHook<(String, Int) -> String> = Hook.declareFilter("hook_tracer_badge");

	public static final definition = WordPress.plugin({hooks: [Hook.filter(badge, NegativeTitles.decorate)]});
}
