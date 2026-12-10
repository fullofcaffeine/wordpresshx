package negative;

import negative.settings.GreetingSettings;
import wordpresshx.WordPress;

/** A page without a title takes the plugin name, which WordPress prints as HTML. */
final class SettingsTitleFromName {
	public static final definition = WordPress.plugin({
		name: "Tom & Jerry",
		settings: [SettingsPage.of(GreetingSettings)]
	});
}
