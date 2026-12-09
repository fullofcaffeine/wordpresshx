package negative;

import negative.settings.GreetingSettings;
import wordpresshx.WordPress;

/** WordPress prints the page title as HTML. */
final class SettingsMarkupTitle {
	public static final definition = WordPress.plugin({
		settings: [SettingsPage.of(GreetingSettings, {title: "Greeting & more"})]
	});
}
