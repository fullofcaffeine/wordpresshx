package negative;

import wordpresshx.WordPress;

final class DuplicateRegistration {
	public static final definition = WordPress.plugin({
		hooks: [
			Hook.filter(Hooks.theTitle, decorate, 20),
			Hook.filter(Hooks.theTitle, decorate, Priority.of(20))
		]
	});

	public static function decorate(title:String):String {
		return title;
	}
}
