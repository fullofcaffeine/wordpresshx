package negative;

import wordpresshx.WordPress;

final class MarkupPackageString {
	public static final definition = WordPress.plugin({hooks: [Hook.filter(Hooks.theTitle, fixture.markup.Badge.plain)]});
}
