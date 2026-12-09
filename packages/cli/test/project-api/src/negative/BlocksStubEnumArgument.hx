package negative;

import fixture.editor.Helpers;
import wordpresshx.WordPress;

/** A browser class as the argument of a server enum's constructor. */
final class BlocksStubEnumArgument {
	public static final definition = WordPress.plugin();
}

enum StubState {
	Shown(helpers:Helpers);
	Hidden;
}
