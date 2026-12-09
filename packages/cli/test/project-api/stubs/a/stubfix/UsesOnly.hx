package stubfix;

import stubfix.editor.Only;

/** Server code that calls Only.run. */
final class UsesOnly {
	public static function value():Int {
		return Only.run();
	}
}
