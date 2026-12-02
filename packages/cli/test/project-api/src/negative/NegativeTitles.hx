package negative;

import wordpresshx.WordPress;

/** Helpers for negative fixtures; not fixtures themselves. */
final class NegativeTitles {
	public static function decorate(title:String):String {
		return title;
	}

	public static function action(registration:HookRegistration):HookRegistration {
		return registration;
	}
}
