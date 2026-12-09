package negative;

import fixture.editor.Board;
import fixture.editor.Readiness;
import wordpresshx.WordPress;

/** A sidebar view that is not a static member reference. */
final class EditorSidebarViewNotMember {
	public static final definition = WordPress.plugin({
		editor: [Editor.sidebar(() -> null, {title: "Readiness"})]
	});
}
