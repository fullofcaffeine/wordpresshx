package negative;

import negative.settings.GreetingSettings;
import wordpresshx.WordPress;

/** Its name is reserved in the generated PHP adapter. */
final class SettingsSanitizeReserved {
	public static final definition = WordPress.plugin({
		settings: [
			SettingsPage.of(GreetingSettings, {sanitize: {greeting: NegativeSettings.__trim}})
		]
	});
}
