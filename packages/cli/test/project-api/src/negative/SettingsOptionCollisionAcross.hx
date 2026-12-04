package negative;

import negative.settings.GreetingSettings;
import wordpresshx.WordPress;

/** Two settings classes cannot store one option. */
final class SettingsOptionCollisionAcross {
	public static final definition = WordPress.plugin({
		settings: [
			SettingsPage.of(GreetingSettings),
			SettingsPage.of(negative.settings.EchoSettings, {title: "Echo"})
		]
	});
}
