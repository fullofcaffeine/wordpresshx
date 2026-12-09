package negative;

import fixture.editor.Board;
import fixture.editor.Readiness;
import wordpresshx.WordPress;

/** One post type listed twice. */
final class EditorSidebarPostTypeTwice {
	public static final definition = WordPress.plugin({
		editor: [
			Editor.sidebar(Readiness.render, {title: "Readiness", postTypes: ["post", "post"]})
		]
	});
}
