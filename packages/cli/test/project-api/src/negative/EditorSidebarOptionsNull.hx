package negative;

import fixture.editor.Readiness;
import wordpresshx.WordPress;

/** Options written as `null` are written: they are not an object literal. */
final class EditorSidebarOptionsNull {
	public static final definition = WordPress.plugin({
		editor: [Editor.sidebar(Readiness.render, null)]
	});
}
