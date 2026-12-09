package negative;

import negative.settings.GreetingSettings;
import negative.settings.SharedSettings;
import wordpresshx.WordPress;

/** A settings class is the only type of its module. */
final class SettingsSharedModule {
	public static final definition = WordPress.plugin({
		settings: [SettingsPage.of(SharedSettings)]
	});
}
