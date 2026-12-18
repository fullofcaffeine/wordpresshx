package negative;

import fixture.editor.Readiness;
import negative.content.*;
import wordpresshx.WordPress;

/** A sidebar for a post type whose `PostTypes.of` is in parentheses, as both compiles read it, and a post type that is not declared. */
final class EditorSidebarPostTypeParenthesized {
	public static final definition = WordPress.plugin({
		postTypes: [(PostTypes.of(Task))],
		editor: [Editor.sidebar(Readiness.render, {title: "Readiness", postTypes: [(Task), Job]})]
	});
}
