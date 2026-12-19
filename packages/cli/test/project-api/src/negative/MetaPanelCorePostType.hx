package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** A panel for core's posts, whose meta the plugin does not declare. */
final class MetaPanelCorePostType {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task)],
		editor: [Editor.metaPanel(Post, {title: "Post details"})]
	});
}
