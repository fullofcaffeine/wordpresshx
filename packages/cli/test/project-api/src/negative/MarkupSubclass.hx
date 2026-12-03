package negative;

import wordpresshx.WordPress;

final class MarkupSubclass extends fixture.markup.Base {
	public static final definition = WordPress.plugin({hooks: [Hook.filter(Hooks.theTitle, NegativeTitles.decorate)]});
}
