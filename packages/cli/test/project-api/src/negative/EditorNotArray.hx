package negative;

import fixture.editor.Board;
import fixture.editor.Readiness;
import wordpresshx.WordPress;

/** The editor entries are not an inline array. */
final class EditorNotArray {
	public static final definition = WordPress.plugin({
		editor: Board.entries
	});
}
