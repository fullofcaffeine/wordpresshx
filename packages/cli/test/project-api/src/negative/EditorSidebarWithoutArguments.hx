package negative;

import wordpresshx.WordPress;

/** A sidebar entry that has no arguments yet. */
final class EditorSidebarWithoutArguments {
	public static final definition = WordPress.plugin({
		editor: [Editor.sidebar()]
	});
}
