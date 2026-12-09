package stubfix;

import stubfix.editor.Both;

/** Server code that calls Both.fromJs. */
final class UsesJs {
	public static function value():Int {
		return Both.fromJs();
	}
}
