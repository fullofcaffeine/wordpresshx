package negative;

import fixture.editor.Board;
import fixture.editor.Readiness;
import wordpresshx.WordPress;

/** An onLoad function outside the editor package. */
final class EditorMemberOutsideEditor {
	public static final definition = WordPress.plugin({
		editor: [Editor.onLoad(NegativeTitles.decorate)]
	});
}
