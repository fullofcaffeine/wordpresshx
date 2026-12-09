package negative;

import negative.settings.GreetingSettings;
import negative.settings.MethodSettings;
import wordpresshx.WordPress;

/** A settings class holds only its settings. */
final class SettingsMethod {
	public static final definition = WordPress.plugin({
		settings: [SettingsPage.of(MethodSettings)]
	});
}
