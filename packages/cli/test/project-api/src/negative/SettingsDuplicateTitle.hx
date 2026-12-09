package negative;

import negative.settings.GreetingSettings;
import wordpresshx.WordPress;

/** Two pages with the plugin name as their title would look alike in the Settings menu. */
final class SettingsDuplicateTitle {
	public static final definition = WordPress.plugin({
		settings: [
			SettingsPage.of(GreetingSettings),
			SettingsPage.of(negative.settings.AdvancedSettings)
		]
	});
}
