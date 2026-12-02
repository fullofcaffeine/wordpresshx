package negative;

import wordpresshx.WordPress;

final class TernaryEntry {
	public static final definition = WordPress.plugin({hooks: [false ? Hook.filter(Hooks.theTitle, decorate) : null]});

	public static function decorate(title:String):String {
		return title;
	}
}
