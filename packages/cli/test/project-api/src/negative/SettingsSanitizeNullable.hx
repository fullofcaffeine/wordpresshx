package negative;

import negative.settings.GreetingSettings;
import wordpresshx.WordPress;

/** WordPress never passes null to a sanitize method the adapter calls. */
final class SettingsSanitizeNullable {
	public static final definition = WordPress.plugin({
		settings: [
			SettingsPage.of(GreetingSettings, {sanitize: {greeting: NegativeSettings.maybeText}})
		]
	});
}
