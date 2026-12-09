package negative;

import negative.settings.GreetingSettings;
import negative.settings.MutableSettings;
import wordpresshx.WordPress;

/** A setting is final. */
final class SettingsMutableField {
	public static final definition = WordPress.plugin({
		settings: [SettingsPage.of(MutableSettings)]
	});
}
