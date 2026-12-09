package negative;

import fixture.editor.Board;
import fixture.editor.Readiness;
import wordpresshx.WordPress;

/** A sidebar option that Editor.sidebar does not have. */
final class EditorSidebarUnknownOption {
	public static final definition = WordPress.plugin({
		editor: [Editor.sidebar(Readiness.render, {title: "Readiness", icon: "yes"})]
	});
}
