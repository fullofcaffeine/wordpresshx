package negative;

import wordpresshx.WordPress;

final class HookFieldNotHook {
	static final title = "the_title";

	public static final definition = WordPress.plugin({hooks: [Hook.filter(title, NegativeTitles.decorate)]});
}
