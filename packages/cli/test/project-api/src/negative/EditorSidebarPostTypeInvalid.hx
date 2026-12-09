package negative;

import fixture.editor.Board;
import fixture.editor.Readiness;
import wordpresshx.WordPress;

/** A post type name with a capital letter. */
final class EditorSidebarPostTypeInvalid {
	public static final definition = WordPress.plugin({
		editor: [
			Editor.sidebar(Readiness.render, {title: "Readiness", postTypes: ["post", "Page"]})
		]
	});
}
