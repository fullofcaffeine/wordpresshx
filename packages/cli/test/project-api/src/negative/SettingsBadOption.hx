package negative;

import negative.settings.GreetingSettings;
import negative.settings.BadOptionSettings;
import wordpresshx.WordPress;

/** @:option names an option the plugin owns. */
final class SettingsBadOption {
	public static final definition = WordPress.plugin({
		settings: [SettingsPage.of(BadOptionSettings)]
	});
}
