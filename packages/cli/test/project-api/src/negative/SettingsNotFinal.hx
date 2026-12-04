package negative;

import negative.settings.GreetingSettings;
import negative.settings.OpenSettings;
import wordpresshx.WordPress;

/** A settings class is final. */
final class SettingsNotFinal {
	public static final definition = WordPress.plugin({
		settings: [SettingsPage.of(OpenSettings)]
	});
}
