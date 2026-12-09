package stubfix;

import stubfix.editor.Both;

/** Server code that calls Both.fromPlain. */
final class UsesPlain {
	public static function value():Int {
		return Both.fromPlain();
	}
}
