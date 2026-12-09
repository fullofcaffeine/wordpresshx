package negative;

import negative.settings.GreetingSettings;
import wordpresshx.WordPress;

/**
	The private compile's view of a rewritten plan (the test passes it as
	wordpress-hx-planned-settings, planned/default-changed.txt): the greeting's
	default changed to one the class does not declare.
**/
final class PlannedDefaultChanged {
	public static final definition = WordPress.plugin({
		settings: [SettingsPage.of(GreetingSettings)]
	});
}
