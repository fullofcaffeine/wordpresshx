package negative;

import fixture.editor.Readiness;
import negative.content.*;
import wordpresshx.WordPress;

/** A sidebar for a post type written as a number. */
final class EditorSidebarPostTypeForm {
	public static final definition = WordPress.plugin({
		editor: [Editor.sidebar(Readiness.render, {title: "Readiness", postTypes: [42]})]
	});
}
