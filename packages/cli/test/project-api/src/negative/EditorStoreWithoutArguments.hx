package negative;

import wordpresshx.WordPress;

final class EditorStoreWithoutArguments {
	public static final definition = WordPress.plugin({
		editor: [Editor.store()]
	});
}
