package negative;

import negative.settings.GreetingSettings;
import negative.settings.CountSettings;
import wordpresshx.WordPress;

/** A setting is a String or a Bool. */
final class SettingsIntField {
	public static final definition = WordPress.plugin({
		settings: [SettingsPage.of(CountSettings)]
	});
}
