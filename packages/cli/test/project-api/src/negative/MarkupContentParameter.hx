package negative;

import wordpresshx.WordPress;

final class MarkupContentParameter {
	public static final definition = WordPress.plugin({hooks: [Hook.filter(Hooks.theTitle, fixture.markup.Badge.fromContent)]});
}
