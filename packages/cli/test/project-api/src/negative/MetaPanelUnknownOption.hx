package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** A panel whose only option is misspelt, so it has no title. */
final class MetaPanelUnknownOption {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task)],
		editor: [Editor.metaPanel(Task, {titel: "Task details"})]
	});
}
