package negative;

import negative.settings.GreetingSettings;
import wordpresshx.WordPress;

/** After the first page, a class named only Settings gives no slug. */
final class SettingsEmptyStem {
	public static final definition = WordPress.plugin({
		settings: [
			SettingsPage.of(GreetingSettings),
			SettingsPage.of(negative.settings.Settings, {title: "More"})
		]
	});
}
