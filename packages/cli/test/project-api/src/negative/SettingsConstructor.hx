package negative;

import negative.settings.GreetingSettings;
import negative.settings.ConstructorSettings;
import wordpresshx.WordPress;

/** A constructor of its own could change the values the adapter passes. */
final class SettingsConstructor {
	public static final definition = WordPress.plugin({
		settings: [SettingsPage.of(ConstructorSettings)]
	});
}
