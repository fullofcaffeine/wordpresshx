package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** WordPress opens a post of a hidden type in the classic editor. */
final class MetaPanelHidden {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task, {hiddenFromVisitors: true})],
		editor: [Editor.metaPanel(Task, {title: "Task details"})]
	});
}
