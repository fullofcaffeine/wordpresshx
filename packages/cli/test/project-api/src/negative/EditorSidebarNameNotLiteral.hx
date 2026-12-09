package negative;

import fixture.editor.Board;
import fixture.editor.Readiness;
import wordpresshx.WordPress;

/** A sidebar name that is not a literal. */
final class EditorSidebarNameNotLiteral {
	public static final definition = WordPress.plugin({
		editor: [Editor.sidebar(Readiness.render, {title: "Readiness", name: Board.title})]
	});
}
