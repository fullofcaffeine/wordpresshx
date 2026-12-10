package negative;

import wordpresshx.WordPress;

/** The generated PHP calls a callback through its class's path, which only a module's main class has. */
final class CallbackSecondaryClass {
	public static final definition = WordPress.plugin({hooks: [Hook.filter(Hooks.theTitle, TitleHelper.decorate)]});
}

final class TitleHelper {
	public static function decorate(title:String):String {
		return title;
	}
}
