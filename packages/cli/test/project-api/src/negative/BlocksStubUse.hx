package negative;

import fixture.editor.Helpers;
import wordpresshx.WordPress;

/** Server code that calls browser code: the call types against the stub, and the check after typing refuses it. */
final class BlocksStubUse {
	public static final definition = WordPress.plugin();

	public static function caption():String {
		return Helpers.label();
	}
}
