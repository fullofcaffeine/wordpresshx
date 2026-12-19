package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** A panel with an option besides its title. */
final class MetaPanelOtherOption {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task)],
		editor: [Editor.metaPanel(Task, {title: "Task details", label: "Task"})]
	});
}
