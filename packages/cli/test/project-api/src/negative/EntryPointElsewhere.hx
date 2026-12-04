package negative;

import negative.settings.GreetingSettings;
import wordpresshx.WordPress;

/** The project's entry point is negative.Site (the test passes it as wordpress-hx-entry-point), not this class. */
final class EntryPointElsewhere {
	public static final definition = WordPress.plugin({
		settings: [SettingsPage.of(GreetingSettings)]
	});
}
