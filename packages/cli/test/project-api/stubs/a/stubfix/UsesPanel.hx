package stubfix;

import stubfix.editor.parts.Panel;

/** Server code that calls Panel.open. */
final class UsesPanel {
	public static function value():Int {
		return Panel.open();
	}
}
