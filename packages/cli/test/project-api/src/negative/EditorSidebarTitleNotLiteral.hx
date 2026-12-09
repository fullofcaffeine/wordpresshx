package negative;

import fixture.editor.Board;
import fixture.editor.Readiness;
import wordpresshx.WordPress;

/** A sidebar title that is not a literal. */
final class EditorSidebarTitleNotLiteral {
	public static final definition = WordPress.plugin({
		editor: [Editor.sidebar(Readiness.render, {title: Board.title})]
	});
}
