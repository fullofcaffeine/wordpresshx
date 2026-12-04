package negative;

import negative.settings.GreetingSettings;
import negative.settings.ComputedDefaultSettings;
import wordpresshx.WordPress;

/** A setting's default is a constant the plan records. */
final class SettingsComputedDefault {
	public static final definition = WordPress.plugin({
		settings: [SettingsPage.of(ComputedDefaultSettings)]
	});
}
