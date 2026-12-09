package negative;

import fixture.editor.Helpers;
import wordpresshx.WordPress;

/** Server code that catches a browser class: the catch names the stub, and the check after typing refuses it. */
final class BlocksStubCatch {
	public static final definition = WordPress.plugin();

	public static function caption(run:() -> String):String {
		try {
			return run();
		} catch (error:Helpers) {
			return "caught";
		}
	}
}
