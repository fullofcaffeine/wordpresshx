package stubfix;

import stubfix.editor.Views;

/** Server code that calls Views.alpha. */
final class UsesAlpha {
	public static function value():Int {
		return Views.alpha();
	}
}
