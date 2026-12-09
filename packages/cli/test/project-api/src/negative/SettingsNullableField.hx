package negative;

import negative.settings.GreetingSettings;
import negative.settings.NullableSettings;
import wordpresshx.WordPress;

/** A setting is never null. */
final class SettingsNullableField {
	public static final definition = WordPress.plugin({
		settings: [SettingsPage.of(NullableSettings)]
	});
}
