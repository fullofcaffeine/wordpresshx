package negative;

import fixture.editor.Board;
import fixture.editor.Readiness;
import wordpresshx.WordPress;

/** A sidebar title with a space at its end. */
final class EditorSidebarTitleSpaces {
	public static final definition = WordPress.plugin({
		editor: [Editor.sidebar(Readiness.render, {title: "Readiness "})]
	});
}
