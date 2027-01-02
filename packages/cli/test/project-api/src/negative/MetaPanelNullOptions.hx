package negative;

import negative.content.*;
import wordpresshx.WordPress;

final class MetaPanelNullOptions {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task)],
		editor: [Editor.metaPanel(Task, null)]
	});
}
