package negative;

import wordpresshx.WordPress;

final class MarkupParameter {
	public static final definition = WordPress.plugin({hooks: [Hook.filter(Hooks.theTitle, fixture.markup.Badge.fromMarkup)]});
}
