package negative;

import wordpresshx.WordPress;

final class FilterWrongReturn {
	public static final definition = WordPress.plugin({hooks: [Hook.filter(Hooks.theTitle, titleLength)]});

	public static function titleLength(title:String):Int {
		return title.length;
	}
}
