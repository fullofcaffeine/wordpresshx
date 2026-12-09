package negative;

import wordpresshx.WordPress;

final class LifecycleEditorPackage {
	public static final definition = WordPress.plugin({onUninstall: negative.editor.EditorCleanup.cleanup});
}
