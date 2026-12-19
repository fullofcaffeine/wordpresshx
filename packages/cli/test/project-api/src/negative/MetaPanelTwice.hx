package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** Two panels for one post type. */
final class MetaPanelTwice {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task)],
		editor: [
			Editor.metaPanel(Task, {title: "Task details"}),
			Editor.metaPanel(Task, {title: "More task details"})
		]
	});
}
