package negative;

import fixture.editor.Readiness;
import negative.content.*;
import wordpresshx.WordPress;

/** A sidebar named as the meta panel of `Task`, listed before the panel. */
final class MetaPanelSidebarNameFirst {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task)],
		editor: [
			Editor.sidebar(Readiness.render, {title: "Readiness", name: "hook-tracer-task-meta"}),
			Editor.metaPanel(Task, {title: "Task details"})
		]
	});
}
