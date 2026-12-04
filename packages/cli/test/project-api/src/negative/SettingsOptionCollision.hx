package negative;

import negative.settings.GreetingSettings;
import negative.settings.CollidingSettings;
import wordpresshx.WordPress;

/** Two fields of one class cannot store one option. */
final class SettingsOptionCollision {
	public static final definition = WordPress.plugin({
		settings: [SettingsPage.of(CollidingSettings)]
	});
}
