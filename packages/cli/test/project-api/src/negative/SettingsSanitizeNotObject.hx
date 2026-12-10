package negative;

import negative.settings.GreetingSettings;
import wordpresshx.WordPress;

/** sanitize maps each field to its method. */
final class SettingsSanitizeNotObject {
	public static final definition = WordPress.plugin({
		settings: [SettingsPage.of(GreetingSettings, {sanitize: NegativeSettings.cleanText})]
	});
}
