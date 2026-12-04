package negative;

import negative.settings.GreetingSettings;
import wordpresshx.WordPress;

/** A sanitize entry names a field of the settings class. */
final class SettingsSanitizeUnknownField {
	public static final definition = WordPress.plugin({
		settings: [
			SettingsPage.of(GreetingSettings, {sanitize: {greting: NegativeSettings.cleanText}})
		]
	});
}
