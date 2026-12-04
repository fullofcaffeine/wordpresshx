package negative;

import negative.settings.GreetingSettings;
import wordpresshx.WordPress;

/** A sanitize method returns the value to store. */
final class SettingsSanitizeReturnType {
	public static final definition = WordPress.plugin({
		settings: [
			SettingsPage.of(GreetingSettings, {sanitize: {greeting: NegativeSettings.isLong}})
		]
	});
}
