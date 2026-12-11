package stubfix.editor;

import does.not.Exist;

/** Source root a's Views: the stub when Haxe searches a first. */
final class Views {
	public static function alpha():Int {
		return 1; // not a member: public static function gamma():Int
	}
}
