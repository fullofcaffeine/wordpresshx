package negative;

import fixture.editor.TaskControls;
import negative.content.*;
import wordpresshx.WordPress;

/** A control for a field that the post type class does not have: a misspelt `due`. */
final class MetaPanelControlsUnknownField {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task)],
		editor: [
			Editor.metaPanel(Task, {title: "Task details", controls: {dew: TaskControls.due}})
		]
	});
}
