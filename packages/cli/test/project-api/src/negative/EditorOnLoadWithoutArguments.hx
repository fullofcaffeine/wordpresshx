package negative;

import wordpresshx.WordPress;

final class EditorOnLoadWithoutArguments {
	public static final definition = WordPress.plugin({
		editor: [Editor.onLoad()]
	});
}
