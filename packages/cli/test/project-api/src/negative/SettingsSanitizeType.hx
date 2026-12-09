package negative;

import negative.settings.GreetingSettings;
import wordpresshx.WordPress;

/** A checkbox is sanitized by a Bool method. */
final class SettingsSanitizeType {
	public static final definition = WordPress.plugin({
		settings: [
			SettingsPage.of(GreetingSettings, {sanitize: {shout: NegativeSettings.cleanText}})
		]
	});
}
