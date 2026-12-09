package negative;

import negative.settings.GreetingSettings;
import negative.settings.PrivateFieldSettings;
import wordpresshx.WordPress;

/** Every field of a settings class is a setting. */
final class SettingsPrivateField {
	public static final definition = WordPress.plugin({
		settings: [SettingsPage.of(PrivateFieldSettings)]
	});
}
