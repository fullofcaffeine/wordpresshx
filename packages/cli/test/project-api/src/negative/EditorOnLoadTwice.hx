package negative;

import fixture.editor.Board;
import fixture.editor.Readiness;
import wordpresshx.WordPress;

/** One onLoad function listed twice. */
final class EditorOnLoadTwice {
	public static final definition = WordPress.plugin({
		editor: [Editor.onLoad(Board.watch), Editor.onLoad(Board.watch)]
	});
}
