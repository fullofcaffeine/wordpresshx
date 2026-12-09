package negative;

import negative.settings.GreetingSettings;
import wordpresshx.WordPress;

/** SettingsPage.of takes a settings class. */
final class SettingsNotAClass {
	public static final definition = WordPress.plugin({
		settings: [SettingsPage.of("GreetingSettings")]
	});
}
