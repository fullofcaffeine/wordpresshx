package negative;

import fixture.editor.Board;
import fixture.editor.Readiness;
import wordpresshx.WordPress;

/** The plugin slug 2fa-tools starts with a digit, so the derived sidebar name is invalid. */
final class EditorSidebarDerivedNameInvalid {
	public static final definition = WordPress.plugin({
		editor: [Editor.sidebar(Readiness.render, {title: "Readiness"})]
	});
}
