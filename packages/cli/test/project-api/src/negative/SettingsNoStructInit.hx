package negative;

import negative.settings.GreetingSettings;
import negative.settings.PlainSettings;
import wordpresshx.WordPress;

/** The adapter builds a settings object with the constructor @:structInit gives it. */
final class SettingsNoStructInit {
	public static final definition = WordPress.plugin({
		settings: [SettingsPage.of(PlainSettings)]
	});
}
