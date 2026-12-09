package negative;

import fixture.editor.Board;
import fixture.editor.Readiness;
import wordpresshx.WordPress;

/** An editor entry outside WordPress.plugin. */
final class EditorOutsidePlugin {
	static final loose = Editor.onLoad(Board.watch);

	public static final definition = WordPress.plugin();
}
