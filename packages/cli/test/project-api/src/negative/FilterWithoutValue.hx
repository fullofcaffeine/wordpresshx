package negative;

import wordpresshx.WordPress;

final class FilterWithoutValue {
	public static final definition = WordPress.plugin({hooks: [Hook.filter(Hooks.theTitle, fixedTitle)]});

	public static function fixedTitle():String {
		return "fixed";
	}
}
