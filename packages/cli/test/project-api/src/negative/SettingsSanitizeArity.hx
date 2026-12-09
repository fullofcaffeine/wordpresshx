package negative;

import negative.settings.GreetingSettings;
import wordpresshx.WordPress;

/** WordPress passes a sanitize method only the submitted value. */
final class SettingsSanitizeArity {
	public static final definition = WordPress.plugin({
		settings: [
			SettingsPage.of(GreetingSettings, {sanitize: {greeting: NegativeSettings.cleanWith}})
		]
	});
}
