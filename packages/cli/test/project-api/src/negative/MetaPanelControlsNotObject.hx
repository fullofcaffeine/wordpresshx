package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** `controls` written as a list, not an object literal keyed by field. */
final class MetaPanelControlsNotObject {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task)],
		editor: [Editor.metaPanel(Task, {title: "Task details", controls: [Hidden]})]
	});
}
