package negative;

import wordpresshx.WordPress;

final class DeclaredDuplicateRegistration {
	public static final badge:FilterHook<(label:String, count:Int) -> String> = Hook.declareFilter("hook_tracer_badge");

	public static final definition = WordPress.plugin({
		hooks: [
			Hook.filter(badge, NegativeTitles.decorate),
			Hook.filter(badge, NegativeTitles.decorate, Priority.Default)
		]
	});
}
