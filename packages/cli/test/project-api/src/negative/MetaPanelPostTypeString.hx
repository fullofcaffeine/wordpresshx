package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** A panel for a post type named by string. */
final class MetaPanelPostTypeString {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task)],
		editor: [Editor.metaPanel("hook_tracer_task", {title: "Task details"})]
	});
}
