package negative;

import fixture.markup.NegativeViews;
import wordpresshx.CoreHooks;
import wordpresshx.WordPress;

final class HookPostInMarkup {
	public static final definition = WordPress.plugin({hooks: [Hook.filter(CoreHooks.getTheExcerpt, NegativeViews.excerpt)]});
}
