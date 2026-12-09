package negative;

import negative.settings.GreetingSettings;
import negative.settings.LongSettings;
import wordpresshx.WordPress;

/** WordPress option names have at most 191 characters. */
final class SettingsLongOption {
	public static final definition = WordPress.plugin({
		settings: [SettingsPage.of(LongSettings)]
	});
}
