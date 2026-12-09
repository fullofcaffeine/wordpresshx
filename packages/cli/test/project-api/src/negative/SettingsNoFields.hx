package negative;

import negative.settings.GreetingSettings;
import negative.settings.EmptySettings;
import wordpresshx.WordPress;

/** A settings class has at least one setting. */
final class SettingsNoFields {
	public static final definition = WordPress.plugin({
		settings: [SettingsPage.of(EmptySettings)]
	});
}
