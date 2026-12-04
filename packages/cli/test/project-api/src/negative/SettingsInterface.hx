package negative;

import negative.settings.GreetingSettings;
import negative.settings.InterfaceSettings;
import wordpresshx.WordPress;

/** A settings class implements nothing. */
final class SettingsInterface {
	public static final definition = WordPress.plugin({
		settings: [SettingsPage.of(InterfaceSettings)]
	});
}
