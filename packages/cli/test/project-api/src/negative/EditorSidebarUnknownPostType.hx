package negative;

import fixture.editor.Readiness;
import negative.content.*;
import wordpresshx.WordPress;

final class EditorSidebarUnknownPostType {
	public static final definition = WordPress.plugin({
		editor: [Editor.sidebar(Readiness.render, {title: "Readiness", postTypes: [Job]})]
	});
}
