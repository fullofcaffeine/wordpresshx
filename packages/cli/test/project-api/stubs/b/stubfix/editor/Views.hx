package stubfix.editor;

import does.not.Exist;

/** The second source root's Views: Haxe never reads it, so neither does the stub scan. */
final class Views {
	public static function beta():Int {
		return 2;
	}
}
