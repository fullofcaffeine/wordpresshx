package negative;

import negative.content.*;
import wordpresshx.WordPress;

final class MetaPanelTitleNotLiteral {
	static final title = "Task details";

	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task)],
		editor: [Editor.metaPanel(Task, {title: title})]
	});
}
