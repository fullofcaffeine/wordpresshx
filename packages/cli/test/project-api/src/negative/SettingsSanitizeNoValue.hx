package negative;

import negative.settings.GreetingSettings;
import wordpresshx.WordPress;

/** WordPress passes a sanitize method the submitted value. */
final class SettingsSanitizeNoValue {
	public static final definition = WordPress.plugin({
		settings: [
			SettingsPage.of(GreetingSettings, {sanitize: {greeting: NegativeSettings.defaultText}})
		]
	});
}
