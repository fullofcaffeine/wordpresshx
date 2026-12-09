package negative;

import negative.settings.GreetingSettings;
import negative.settings.StaticSettings;
import wordpresshx.WordPress;

/** A settings class holds only its settings. */
final class SettingsStaticMember {
	public static final definition = WordPress.plugin({
		settings: [SettingsPage.of(StaticSettings)]
	});
}
