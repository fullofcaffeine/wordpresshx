package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** A panel with a sidebar's `postTypes`, which it does not take. */
final class MetaPanelPostTypesOption {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task)],
		editor: [Editor.metaPanel(Task, {title: "Task details", postTypes: [Task]})]
	});
}
