package negative;

import wordpresshx.WordPress;

final class DeclaredWithoutType {
	public static final badge = Hook.declareFilter("hook_tracer_badge");

	public static final definition = WordPress.plugin({hooks: [Hook.filter(badge, NegativeTitles.decorate)]});
}
