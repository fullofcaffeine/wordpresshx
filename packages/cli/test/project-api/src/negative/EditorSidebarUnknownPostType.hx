package negative;

import fixture.editor.Readiness;
import negative.content.*;
import wordpresshx.WordPress;

/** A sidebar for a class that is not a declared post type. */
final class EditorSidebarUnknownPostType {
	public static final definition = WordPress.plugin({
		editor: [Editor.sidebar(Readiness.render, {title: "Readiness", postTypes: [Job]})]
	});
}
