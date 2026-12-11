package negative;

import wordpresshx.WordPress;

/** A priority is a number, which WordPress compares; a word such as "late" is no priority. */
final class PriorityString {
	public static final definition = WordPress.plugin({hooks: [Hook.filter(Hooks.theTitle, decorate, "late")]});

	public static function decorate(title:String):String {
		return title;
	}
}
