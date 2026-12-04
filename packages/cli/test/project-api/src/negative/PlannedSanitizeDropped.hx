package negative;

import negative.settings.GreetingSettings;
import wordpresshx.WordPress;

/**
	The private compile's view of a rewritten plan (the test passes it as
	wordpress-hx-planned-settings, planned/sanitize-dropped.txt): the greeting's
	sanitize method dropped, so WordPress would store submitted text without it.
**/
final class PlannedSanitizeDropped {
	public static final definition = WordPress.plugin({
		settings: [
			SettingsPage.of(GreetingSettings, {sanitize: {greeting: NegativeSettings.cleanText}})
		]
	});
}
