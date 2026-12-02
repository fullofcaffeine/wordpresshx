package negative;

import wordpresshx.WordPress;

final class OutsideSourceRoot {
	public static final definition = WordPress.plugin({hooks: [Hook.filter(Hooks.theTitle, StringTools.trim)]});
}
