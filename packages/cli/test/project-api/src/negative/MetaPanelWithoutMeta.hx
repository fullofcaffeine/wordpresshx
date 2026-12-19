package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** A panel for a post type whose class has no fields. */
final class MetaPanelWithoutMeta {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Job)],
		editor: [Editor.metaPanel(Job, {title: "Job details"})]
	});
}
