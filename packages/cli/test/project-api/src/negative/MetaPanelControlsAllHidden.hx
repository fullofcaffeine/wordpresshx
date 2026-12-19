package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** Every field hidden: the panel would be empty. */
final class MetaPanelControlsAllHidden {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task)],
		editor: [
			Editor.metaPanel(Task, {title: "Task details", controls: {due: Hidden, estimate: Hidden}})
		]
	});
}
