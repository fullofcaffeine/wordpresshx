package negative;

import fixture.editor.Readiness;
import negative.content.Task as Chore;
import wordpresshx.WordPress;

/** A post type class named by one alias in `PostTypes.of` and in a sidebar, which the editor script reads as another post type. */
final class EditorSidebarPostTypeAliasBoth {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Chore)],
		editor: [Editor.sidebar(Readiness.render, {title: "Readiness", postTypes: [Chore]})]
	});
}
