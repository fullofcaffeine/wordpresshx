package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** A misspelt `controls`: the fix renames it, although `title` is set. */
final class MetaPanelControlsOption {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task)],
		editor: [Editor.metaPanel(Task, {title: "Task details", control: {due: Hidden}})]
	});
}
