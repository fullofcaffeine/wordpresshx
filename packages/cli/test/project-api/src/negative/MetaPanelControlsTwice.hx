package negative;

import fixture.editor.TaskControls;
import negative.content.*;
import wordpresshx.WordPress;

/** One field listed twice in `controls`, once hidden and once with a control. */
final class MetaPanelControlsTwice {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task)],
		editor: [
			Editor.metaPanel(Task, {title: "Task details", controls: {due: Hidden, due: TaskControls.due}})
		]
	});
}
