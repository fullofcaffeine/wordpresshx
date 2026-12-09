package negative;

import negative.settings.GreetingSettings;
import negative.settings.AcronymSettings;
import wordpresshx.WordPress;

/** Two capitals in a row would not read back from the option name. */
final class SettingsAcronymField {
	public static final definition = WordPress.plugin({
		settings: [SettingsPage.of(AcronymSettings)]
	});
}
