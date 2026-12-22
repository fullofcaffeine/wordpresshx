package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** A control that is server code, outside the editor package. */
final class MetaPanelControlOutside {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task)],
		editor: [
			Editor.metaPanel(Task, {title: "Task details", controls: {due: NegativeTitles.decorate}})
		]
	});
}
