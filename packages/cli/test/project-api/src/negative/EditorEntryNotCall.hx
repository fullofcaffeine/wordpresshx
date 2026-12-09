package negative;

import fixture.editor.Board;
import fixture.editor.Readiness;
import wordpresshx.WordPress;

/** An editor entry that is not an Editor call. */
final class EditorEntryNotCall {
	public static final definition = WordPress.plugin({
		editor: [Board.watch]
	});
}
