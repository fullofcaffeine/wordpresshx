package negative;

import fixture.markup.InlineViews;
import wordpresshx.WordPress;

/** A markup hook callback must be a normal static method, not inline. */
final class MarkupInlineHookCallback {
	public static final definition = WordPress.plugin({
		hooks: [Hook.filter(Hooks.theTitle, InlineViews.title)]
	});
}
