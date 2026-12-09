package negative;

import negative.settings.GreetingSettings;
import wordpresshx.WordPress;

/** Each settings class is one page. */
final class SettingsListedTwice {
	public static final definition = WordPress.plugin({
		settings: [
			SettingsPage.of(GreetingSettings),
			SettingsPage.of(GreetingSettings, {title: "Again"})
		]
	});
}
