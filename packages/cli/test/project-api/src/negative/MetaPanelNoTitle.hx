package negative;

import negative.content.*;
import wordpresshx.WordPress;

final class MetaPanelNoTitle {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task)],
		editor: [Editor.metaPanel(Task, {})]
	});
}
