package negative;

import negative.settings.GreetingSettings;
import negative.settings.MissingDefaultSettings;
import wordpresshx.WordPress;

/** Every setting has a default. */
final class SettingsMissingDefault {
	public static final definition = WordPress.plugin({
		settings: [SettingsPage.of(MissingDefaultSettings)]
	});
}
