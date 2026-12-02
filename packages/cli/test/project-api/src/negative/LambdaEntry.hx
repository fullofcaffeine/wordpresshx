package negative;

import wordpresshx.WordPress;

final class LambdaEntry {
	public static final definition = WordPress.plugin({hooks: [() -> Hook.filter(Hooks.theTitle, decorate)]});

	public static function decorate(title:String):String {
		return title;
	}
}
