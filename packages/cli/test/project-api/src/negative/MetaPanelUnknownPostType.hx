package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** A panel for a class that `postTypes` does not declare. */
final class MetaPanelUnknownPostType {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task)],
		editor: [Editor.metaPanel(Job, {title: "Job details"})]
	});
}
