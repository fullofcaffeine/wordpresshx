package stubfix;

import stubfix.editor.Views;

/** Server code that calls Views.beta. */
final class UsesBeta {
	public static function value():Int {
		return Views.beta();
	}
}
