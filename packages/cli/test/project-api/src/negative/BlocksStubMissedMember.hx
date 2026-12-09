package negative;

import fixture.editor.Helpers;
import wordpresshx.WordPress;

/** A member that the stub scan does not see gets Haxe's own error. */
final class BlocksStubMissedMember {
	public static final definition = WordPress.plugin();

	public static function count():Int {
		return Helpers.split();
	}
}
