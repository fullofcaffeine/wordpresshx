package negative;

import fixture.editor.Readiness;
import negative.content.*;
import wordpresshx.WordPress;

/** A sidebar named as the meta panel of `Task` is: `<slug>-task-meta`. */
final class MetaPanelSidebarName {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task)],
		editor: [
			Editor.metaPanel(Task, {title: "Task details"}),
			Editor.sidebar(Readiness.render, {title: "Readiness", name: "hook-tracer-task-meta"})
		]
	});
}
