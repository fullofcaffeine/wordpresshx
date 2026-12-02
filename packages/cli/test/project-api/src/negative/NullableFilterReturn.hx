package negative;

import wordpresshx.WordPress;

final class NullableFilterReturn {
	public static final definition = WordPress.plugin({hooks: [Hook.filter(Hooks.theTitle, maybeTitle)]});

	public static function maybeTitle(title:String):Null<String> {
		return title;
	}
}
