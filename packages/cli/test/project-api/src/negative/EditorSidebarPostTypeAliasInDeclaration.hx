package negative;

import fixture.editor.Readiness;
import negative.content.Task;
import negative.content.Task as Chore;
import wordpresshx.WordPress;

/** A post type class named by an alias in `PostTypes.of` and by its own name in a sidebar. */
final class EditorSidebarPostTypeAliasInDeclaration {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Chore, {name: "ht_task"})],
		editor: [Editor.sidebar(Readiness.render, {title: "Readiness", postTypes: [Task]})]
	});
}
