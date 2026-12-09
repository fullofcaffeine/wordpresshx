package negative;

import negative.settings.GreetingSettings;
import wordpresshx.WordPress;

/** Compiled as the plugin media: the first page's slug would be a WordPress settings group. */
final class SettingsCoreGroup {
	public static final definition = WordPress.plugin({
		settings: [SettingsPage.of(GreetingSettings)]
	});
}
