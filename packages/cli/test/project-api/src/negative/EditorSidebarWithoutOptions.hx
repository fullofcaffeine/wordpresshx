package negative;

import fixture.editor.Readiness;
import wordpresshx.WordPress;

/** A sidebar whose options are not written yet. */
final class EditorSidebarWithoutOptions {
	public static final definition = WordPress.plugin({
		editor: [Editor.sidebar(Readiness.render)]
	});
}
