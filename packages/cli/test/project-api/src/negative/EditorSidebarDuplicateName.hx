package negative;

import fixture.editor.Board;
import fixture.editor.Readiness;
import wordpresshx.WordPress;

/** Two sidebars of one view class get the same derived name. */
final class EditorSidebarDuplicateName {
	public static final definition = WordPress.plugin({
		editor: [
			Editor.sidebar(Readiness.render, {title: "Readiness"}),
			Editor.sidebar(Readiness.compact, {title: "Compact"})
		]
	});
}
