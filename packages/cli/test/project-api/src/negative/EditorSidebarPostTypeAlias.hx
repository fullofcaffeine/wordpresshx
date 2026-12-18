package negative;

import fixture.editor.Readiness;
import negative.content.Task as Chore;
import wordpresshx.WordPress;

/** A sidebar for a post type class named by an alias, which the editor script cannot follow. */
final class EditorSidebarPostTypeAlias {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(negative.content.Task)],
		editor: [Editor.sidebar(Readiness.render, {title: "Readiness", postTypes: [Chore]})]
	});
}
