package negative;

import fixture.editor.Board;
import fixture.editor.Readiness;
import wordpresshx.WordPress;

/** One store listed twice. */
final class EditorStoreTwice {
	public static final definition = WordPress.plugin({
		editor: [Editor.store(Board.store), Editor.store(Board.store)]
	});
}
