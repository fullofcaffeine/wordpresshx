package stubfix;

import stubfix.editor.Views;

/** Server code that calls Views.gamma, which only a line comment of Views names. */
final class UsesGamma {
	public static function value():Int {
		return Views.gamma();
	}
}
