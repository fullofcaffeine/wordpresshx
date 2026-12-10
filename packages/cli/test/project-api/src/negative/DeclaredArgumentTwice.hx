package negative;

import wordpresshx.WordPress;

final class DeclaredArgumentTwice {
	public static final badge:FilterHook<(label:String, label:String) -> String> = Hook.declareFilter("hook_tracer_badge");
	public static final definition = WordPress.plugin({hooks: [Hook.filter(badge, NegativeTitles.decorate)]});
}
