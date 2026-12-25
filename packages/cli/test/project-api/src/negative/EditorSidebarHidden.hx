package negative;

import fixture.editor.Readiness;
import negative.content.*;
import wordpresshx.WordPress;

/** WordPress opens a post of a hidden type in the classic editor, which shows no sidebar. */
final class EditorSidebarHidden {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task, {hiddenFromVisitors: true})],
		editor: [Editor.sidebar(Readiness.render, {title: "Readiness", postTypes: [Post, Task]})]
	});
}
