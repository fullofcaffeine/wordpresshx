package negative;

import fixture.editor.Board;
import fixture.editor.Readiness;
import wordpresshx.WordPress;

/** A sidebar without a title. */
final class EditorSidebarNoTitle {
	public static final definition = WordPress.plugin({
		editor: [Editor.sidebar(Readiness.render, {postTypes: ["post"]})]
	});
}
