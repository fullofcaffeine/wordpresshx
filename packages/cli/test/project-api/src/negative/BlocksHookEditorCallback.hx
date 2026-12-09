package negative;

import fixture.editor.Helpers;
import wordpresshx.WordPress;

/** A hook callback runs on the server, so it cannot be browser code. */
final class BlocksHookEditorCallback {
	public static final definition = WordPress.plugin({
		hooks: [Hook.filter(Hooks.theTitle, Helpers.label)]
	});
}
