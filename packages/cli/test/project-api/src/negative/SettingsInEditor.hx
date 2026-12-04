package negative;

import negative.settings.GreetingSettings;
import wordpresshx.WordPress;

/** A settings class in the editor package would compile to the browser. */
final class SettingsInEditor {
	public static final definition = WordPress.plugin({
		settings: [SettingsPage.of(negative.editor.EditorSettings)]
	});
}
