package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** A panel for a post type that WordPress opens in the classic editor. */
final class MetaPanelWithoutEditor {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task, {supports: [Title]})],
		editor: [Editor.metaPanel(Task, {title: "Task details"})]
	});
}
