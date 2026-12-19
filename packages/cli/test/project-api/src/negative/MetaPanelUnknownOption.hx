package negative;

import negative.content.*;
import wordpresshx.WordPress;

final class MetaPanelUnknownOption {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task)],
		editor: [Editor.metaPanel(Task, {title: "Task details", postTypes: [Task]})]
	});
}
