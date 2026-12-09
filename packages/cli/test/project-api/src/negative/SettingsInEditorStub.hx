package negative;

import fixture.editor.FAQItem;
import wordpresshx.WordPress;

/** Settings are read on the server, so the class cannot be browser code. */
final class SettingsInEditorStub {
	public static final definition = WordPress.plugin({
		settings: [SettingsPage.of(FAQItem)]
	});
}
